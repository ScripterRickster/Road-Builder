--[[
	Sources: Piece sources: the Part / MeshPart templates every piece is cloned from (prepareSources), and custom meshes.
]]

local Config = require(script.Parent.Config)
local CustomMaterials = require(script.Parent.CustomMaterials)
local Lanes = require(script.Parent.Lanes)
local Templates = require(script.Parent.Templates)
local PieceTemplates = require(script.Parent.PieceTemplates)
local MarkingTexture = require(script.Parent.MarkingTexture)

local AssetService = Config.AssetService
local InsertService = Config.InsertService
local S = Config.S
local toColor = Config.toColor
local Materials = CustomMaterials.Materials
local laneLayout = Lanes.laneLayout
local getTemplate = Templates.getTemplate
local barrierTemplate = PieceTemplates.barrierTemplate
local sidewalkTemplate = PieceTemplates.sidewalkTemplate
local platformPart = PieceTemplates.platformPart
local platformOverlap = PieceTemplates.platformOverlap
local platformTemplate = PieceTemplates.platformTemplate
local platformEdgeTemplate = PieceTemplates.platformEdgeTemplate
local edgeBarriersOn = PieceTemplates.edgeBarriersOn
local medianBarrierOn = PieceTemplates.medianBarrierOn
local cachedMarkingTexture = MarkingTexture.cachedMarkingTexture
local Tuning = Config.Tuning

--------------------------------------------------------------------------------
-- Piece sources (Part or MeshPart templates)
--------------------------------------------------------------------------------

local meshCache = {}

local function assetUri(id)
	local num = id:match("^%s*(%d+)%s*$")
	return if num then "rbxassetid://" .. num else id
end

local function loadMesh(id)
	local uri = assetUri(id)
	local key = uri .. "|" .. S.MeshCollision
	if meshCache[key] then
		return meshCache[key]
	end
	local fidelity = Enum.CollisionFidelity[S.MeshCollision]
	-- (it waits for Roblox: the panel's own settings in force meanwhile, see Config.outside)
	local ok, result = pcall(Config.outside, function()
		return AssetService:CreateMeshPartAsync(Content.fromUri(uri), {
			CollisionFidelity = fidelity,
			RenderFidelity = Enum.RenderFidelity.Automatic,
		})
	end)
	if not ok then
		-- older Studio builds only have the InsertService variant
		ok, result = pcall(Config.outside, function()
			return InsertService:CreateMeshPartAsync(uri, fidelity, Enum.RenderFidelity.Automatic)
		end)
	end
	if not ok then
		error("Could not load mesh " .. uri .. ": " .. tostring(result), 0)
	end
	meshCache[key] = result
	return result
end

local function finishBase(base: any, marking: boolean): any
	base.Anchored = true
	base.CanTouch = false
	-- a flat road's shadow lands under itself, so skipping it only saves shadow-map work
	base.CastShadow = not marking and S.RoadShadows
	if marking then
		-- (Markings Can Collide: off, nothing bumps over them and raycasts pass through)
		base.CanCollide = S.MarkingsCollide == true
		base.CanQuery = S.MarkingsCollide == true
	end
	return base
end

-- variant: the MaterialVariant (custom material) name, if any; mesh: a plain MeshPart brick instead of a block Part
local function partBase(color: any, material: any, marking: boolean, shape: any?, variant: string?, mesh: boolean?): any
	local p = Instance.new(if mesh and not shape then "MeshPart" else "Part")
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Color = color
	p.Material = material
	p.MaterialVariant = variant or ""
	if shape then
		p.Shape = shape
	end
	return finishBase(p, marking)
end

-- useMesh: a custom mesh (template or mesh ID); else plain: a plain MeshPart brick, not a Part
local function makeSource(
	useMesh: boolean,
	template: any,
	meshId: string,
	marking: boolean,
	color: any,
	material: any,
	variant: string?,
	plain: boolean?
): any
	if not useMesh then
		return { base = partBase(color, material, marking, nil, variant, plain), tile = 0 }
	end
	local base
	if template and template.Parent then
		base = template:Clone()
		if not base then
			error("Template '" .. template.Name .. "' has Archivable turned off.", 0)
		end
		Templates.plain(base)
		if marking then
			base.Color = color
		end
	elseif meshId ~= "" then
		base = loadMesh(meshId):Clone()
		base.Color = color
		base.Material = material
		base.MaterialVariant = variant or ""
	else
		error((if marking then "Lines Use Custom Mesh" else "Road Uses Custom Mesh")
			.. " is on, but no template or mesh ID is set (More > Part, Union Or Mesh).", 0)
	end
	return {
		base = finishBase(base, marking),
		axisX = S.MeshAxis == "X",
		tile = if marking then 0 else S.MeshTile,
	}
end

-- What a road is built of, its settings in force. rises: it rises to a level crossing (see Crossings), on walls of its own.
local function prepareSources(rises: boolean?): any
	local textured = S.MarkingStyle == "Texture"
	if textured and S.RoadMesh then
		error("Texture markings need a road without a custom mesh: turn off Road Uses Custom Mesh (More > Part, Union Or Mesh).", 0)
	end
	if textured and S.TwoWay and S.MedianType == "Open" then
		error("An Open median needs Parts markings: set Markings As to Parts (Road > Markings), or pick another Median Type.", 0)
	end
	-- (the edge barriers' and the median barrier's, each of its own type)
	local barrier: any = if edgeBarriersOn() then barrierTemplate() else nil
	local medianBarrier: any = if medianBarrierOn() then barrierTemplate(true) else nil
	local bw, mbw = barrier and barrier.width, medianBarrier and medianBarrier.width
	local markMat, markVariant = Materials.forKey("MarkingMaterial")
	local markTemplate: any = getTemplate("Marking")
	local roadMat, roadVariant = Materials.forKey("RoadMaterial")
	local road: any = makeSource(S.RoadMesh, getTemplate("Road"), S.RoadMeshId, false, toColor(S.RoadColor), roadMat,
		roadVariant, S.RoadAs == "MeshPart")
	if textured then
		local uri: string? = if S.MarkingTextureId ~= ""
			then assetUri(S.MarkingTextureId)
			else cachedMarkingTexture(bw, mbw)
		if not uri then
			-- (a copy from the Creator Store can't make the image: see Config.CLOUD_PLUGIN)
			error(if Config.CLOUD_PLUGIN
				then "No marking texture: paste an image's ID in Marking Texture ID (Road > Markings)."
				else "There's no marking texture for these settings yet: press Create Marking Texture (Road > Markings), wait till it says "
					.. "Uploaded, then build again. Or set Markings As to Parts there.", 0)
		end
		local tex: any = Instance.new("Texture")
		tex.Name = "Markings"
		tex.Face = Enum.NormalId.Front
		tex.StudsPerTileU = S.Width
		tex.StudsPerTileV = S.DashLength + S.GapLength
		if not pcall(function()
				tex.ColorMapContent = Content.fromUri(uri)
			end) then
			tex.Texture = uri
		end
		tex.Parent = road.base
		road.faceUp, road.period = true, S.DashLength + S.GapLength
		-- (bike lanes painted in too: their symbols a texture of their own, one tile Symbol Every studs long, over it)
		if S.BikeLanesInTexture and S.BikeSymbols and (S.LeftBikeLane or S.RightBikeLane) then
			local symbolsUri: string? = cachedMarkingTexture(bw, mbw, true)
			if not symbolsUri then
				error("There's no bike symbol texture for these settings yet: press Create Marking Texture (Road > Markings), wait till it says "
					.. "Uploaded, then build again.", 0)
			end
			local sym: any = Instance.new("Texture")
			sym.Name = "BikeSymbols"
			sym.Face = Enum.NormalId.Front
			sym.ZIndex = 2
			sym.StudsPerTileU = S.Width
			sym.StudsPerTileV = math.max(S.BikeSymbolSpacing, 10)
			if not pcall(function()
					sym.ColorMapContent = Content.fromUri(symbolsUri)
				end) then
				sym.Texture = symbolsUri
			end
			sym.Parent = road.base
			road.symbolTile = sym.StudsPerTileV
		end
	end
	-- A raised median (Raised, Grass): an island between its lines, a hair inside them, Curb Height tall and reaching
	-- down into the road as a barrier does (clear of the road's bottom), as a template for emitBarrier along the middle of
	-- the lanes (x across it from its middle); with Curb Width, curbs of their own along its sides. One part (three with
	-- curbs) per run, overlapping runs a level step apart (wide as it is, where they tilt apart on a climbing bend their
	-- tops cross further from the joint than they overlap).
	local median: any = nil
	if S.TwoWay and (S.MedianType == "Raised" or S.MedianType == "Grass") then
		local half = laneLayout(bw, mbw).island or 0
		if half >= 0.25 then
			local h = S.CurbHeight
			local depth = h + math.min(Tuning.BARRIER_SINK, math.max(S.Thickness - Tuning.LEVEL_STEP, 0.01))
			local cw = math.clamp(S.CurbWidth, 0, half / 2)
			if S.CurbMaterial == S.MedianMaterial and toColor(S.CurbColor) == toColor(S.MedianColor) then
				cw = 0
			end
			local strips = {}
			for _, slab in {
				{ "Median", -half + cw, half - cw, "MedianMaterial", S.MedianColor },
				{ "Curb", -half, -half + cw, "CurbMaterial", S.CurbColor },
				{ "Curb", half - cw, half, "CurbMaterial", S.CurbColor },
			} do
				if slab[3] - slab[2] >= 0.05 then
					local part: any = Instance.new(if S.MedianAs == "MeshPart" then "MeshPart" else "Part")
					part.Name = slab[1]
					part.Anchored = true
					part.CanTouch = false
					part.TopSurface = Enum.SurfaceType.Smooth
					part.BottomSurface = Enum.SurfaceType.Smooth
					Materials.paint(part, slab[4])
					part.Color = toColor(slab[5])
					local size = Vector3.new(slab[3] - slab[2], depth, 1)
					part.Size = size
					table.insert(strips, {
						base = part, x = (slab[2] + slab[3]) / 2, y = h - depth / 2, rot = CFrame.identity, size = size,
						axis = 3, yAxis = 2, thicken = true, tile = false, lo = slab[2], hi = slab[3],
					})
				end
			end
			median = {
				strips = strips, repeats = {}, lo = -half, hi = half, width = 2 * half, length = 1, pullBack = Tuning.LEVEL_STEP,
				levelStep = Tuning.LEVEL_STEP,
			}
			-- Median End Sidewalk: its end by an intersection's crosswalk paved in the sidewalk's look, Curb Height tall like
			-- the rest of it, laid as two halves (x across each from its middle: see buildGenerated); With Ramps, a ramp up
			-- onto it from the crosswalk on each side (see Plan2.walkRamp), reaching half way in to a landing level with it
			-- that runs on to its middle, the sidewalks' tactile pad on its foot
			if S.MedianEnd ~= "Before Stop Line" then
				local function piece(className: string, name: string): any
					local p: any = Instance.new(className)
					p.Name = name
					p.Anchored = true
					p.CanTouch = false
					p.TopSurface = Enum.SurfaceType.Smooth
					p.BottomSurface = Enum.SurfaceType.Smooth
					Materials.paint(p, "SidewalkMaterial")
					p.Color = toColor(S.SidewalkColor)
					return p
				end
				local slab = piece(if S.MedianAs == "MeshPart" then "MeshPart" else "Part", "Refuge")
				local size = Vector3.new(half, depth, 1)
				slab.Size = size
				median.paved = {
					strips = { {
						base = slab, x = 0, y = h - depth / 2, rot = CFrame.identity, size = size, axis = 3, yAxis = 2, thicken = true,
						tile = false, lo = -half / 2, hi = half / 2,
					} },
					repeats = {}, lo = -half / 2, hi = half / 2, width = half, length = 1, pullBack = Tuning.LEVEL_STEP,
					levelStep = Tuning.LEVEL_STEP,
				}
				if S.MedianEnd == "Sidewalk With Ramps" then
					local ramp: any = {
						slope = piece("WedgePart", "CurbRamp"), under = piece("Part", "CurbRamp"), h = h, down = depth - h, w = half,
					}
					if S.TactilePaving == "Textured" or S.TactilePaving == "Domes" then
						for _, k in { "pad", "dome" } do
							if k == "pad" or S.TactilePaving == "Domes" then
								local p: any = Instance.new("Part")
								p.Name = "TactilePaving"
								p.Anchored, p.CanTouch, p.CanCollide, p.CanQuery, p.CastShadow = true, false, false, false, false
								p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
								p.Material = if k == "pad" and S.TactilePaving == "Textured"
									then Enum.Material.DiamondPlate
									else Enum.Material.SmoothPlastic
								p.Color = toColor(S.TactileColor)
								if k == "dome" then
									p.Shape = Enum.PartType.Cylinder
								end
								ramp[k] = p
							end
						end
					end
					median.ramp = ramp
				end
			end
		end
	end
	local sources: any = {
		road = road,
		textured = textured,
		corner = partBase(road.base.Color, road.base.Material, false, Enum.PartType.Cylinder, road.base.MaterialVariant),
		barrier = barrier,
		medianBarrier = medianBarrier,
		sidewalk = if S.LeftSidewalk or S.RightSidewalk then sidewalkTemplate() else nil,
		median = median,
		-- (functions: emitPlatform works out the platform's span across the road)
		platform = if S.Platform
			then { template = platformTemplate, edge = platformEdgeTemplate, part = platformPart, overlap = platformOverlap }
			else nil,
	}
	-- the wall under a banked road's raised side, and a level crossing's (see BankFill): a block and a wedge
	if (S.BankedCurves or rises) and S.BankFill then
		local function piece(className: string): any
			local p: any = Instance.new(className)
			p.Name = "BankFill"
			p.Anchored = true
			p.CanTouch = false
			p.TopSurface = Enum.SurfaceType.Smooth
			p.BottomSurface = Enum.SurfaceType.Smooth
			Materials.paint(p, "BankFillMaterial")
			p.Color = toColor(S.BankFillColor)
			return p
		end
		sources.fill = { base = piece(if S.PlatformAs == "MeshPart" then "MeshPart" else "Part"), wedge = piece("WedgePart") }
	end
	-- climbing bends are filled with wedges in the road's look (see roadSurface)
	local wedge: any = Instance.new("WedgePart")
	wedge.TopSurface = Enum.SurfaceType.Smooth
	wedge.BottomSurface = Enum.SurfaceType.Smooth
	wedge.Color = road.base.Color
	wedge.Material = road.base.Material
	wedge.MaterialVariant = road.base.MaterialVariant
	sources.wedge = finishBase(wedge, false)
	if (S.LeftShoulder or S.RightShoulder) and S.ShoulderLook == "Custom" then
		-- the emergency lane's own surface, laid on the road like a wide marking
		local shoulderMat, shoulderVariant = Materials.forKey("ShoulderMaterial")
		local base = partBase(toColor(S.ShoulderColor), shoulderMat, true, nil, shoulderVariant, S.ShouldersAs == "MeshPart")
		if S.ShoulderTextureId ~= "" then
			local tex = Instance.new("Texture")
			tex.Name = "Surface"
			tex.Face = Enum.NormalId.Top
			tex.StudsPerTileU = S.ShoulderTileSize
			tex.StudsPerTileV = S.ShoulderTileSize
			local uri = assetUri(S.ShoulderTextureId)
			if not pcall(function()
					tex.ColorMapContent = Content.fromUri(uri)
				end) then
				tex.Texture = uri
			end
			tex.Parent = base
		end
		sources.shoulder = { base = base, tile = 0 }
	end
	if (S.LeftBikeLane or S.RightBikeLane) and not (textured and S.BikeLanesInTexture) then
		-- bike lanes (unless painted into the marking texture): their painted surface (laid on the road like the emergency
		-- lane's), and their symbols' strokes (white, as the lines) and wheels (a white disc, the lane's own look over the
		-- middle of it)
		local bikeMat, bikeVariant = Materials.forKey("BikeLaneMaterial")
		local paint = S.BikeLanePaint
		local inside = if paint then toColor(S.BikeLaneColor) else road.base.Color
		sources.bike = {
			surface = if paint
				then { base = partBase(toColor(S.BikeLaneColor), bikeMat, true, nil, bikeVariant, S.BikeLanesAs == "MeshPart"), tile = 0 }
				else nil,
			mark = { base = partBase(toColor(S.MarkingColor), markMat, true, nil, markVariant, S.LinesAs == "MeshPart"), tile = 0 },
			wheel = partBase(toColor(S.MarkingColor), markMat, true, Enum.PartType.Cylinder, markVariant),
			hub = partBase(inside, if paint then bikeMat else road.base.Material, true, Enum.PartType.Cylinder,
				if paint then bikeVariant else road.base.MaterialVariant),
		}
	end
	if not textured then
		local plain = S.LinesAs == "MeshPart"
		sources.center = makeSource(S.MarkingMesh, markTemplate, S.MarkingMeshId, true, toColor(S.CenterColor), markMat,
			markVariant, plain)
		sources.white = makeSource(S.MarkingMesh, markTemplate, S.MarkingMeshId, true, toColor(S.MarkingColor), markMat,
			markVariant, plain)
	end
	if S.LeftParking or S.RightParking then
		-- parking lanes: their stalls' lines (in the Parking Line Color, as parts whatever Markings As says), their own
		-- surface (Parking Look Custom: laid on the road like the emergency lane's) and wheel stops (concrete blocks,
		-- colliding)
		local surface: any = nil
		if S.ParkingLook == "Custom" then
			local mat, variant = Materials.forKey("ParkingMaterial")
			surface = { base = partBase(toColor(S.ParkingColor), mat, true, nil, variant, S.ParkingAs == "MeshPart"), tile = 0 }
		end
		sources.parking = {
			mark = { base = partBase(toColor(S.ParkingLineColor), markMat, true, nil, markVariant, S.LinesAs == "MeshPart"), tile = 0 },
			surface = surface,
			stop = if S.WheelStops
				then {
					base = partBase(Color3.fromRGB(178, 178, 172), Enum.Material.Concrete, false, nil, nil, S.ParkingAs == "MeshPart"),
					tile = 0,
				}
				else nil,
		}
	end
	if S.LeftTransitLane or S.RightTransitLane or S.LeftHOVLane or S.RightHOVLane then
		-- transit and HOV lanes: their words' and diamonds' strokes (in the Line Color, as parts whatever Markings As says),
		-- their paint (Transit Paint, HOV Paint: laid on the road like a bike lane's), and an HOV lane's barrier (HOV
		-- Separation Barrier: a concrete barrier as the edge barriers' Concrete type is, in its look)
		local lanes: any = {
			mark = { base = partBase(toColor(S.MarkingColor), markMat, true, nil, markVariant, S.LinesAs == "MeshPart"), tile = 0 },
		}
		for _, kind in { "Transit", "HOV" } do
			if S[kind .. "Paint"] then
				local mat, variant = Materials.forKey(kind .. "Material")
				lanes[kind] = {
					base = partBase(toColor(S[kind .. "Color"]), mat, true, nil, variant, S.TransitLanesAs == "MeshPart"), tile = 0,
				}
			end
		end
		if (S.LeftHOVLane or S.RightHOVLane) and S.HOVSeparation == "Barrier" then
			local h, w = S.BarrierHeight, math.max(S.BarrierWidth, 0.2)
			local sink = math.max(math.min(Tuning.BARRIER_SINK, S.Thickness - Tuning.LEVEL_STEP), 0.01)
			local p: any = Instance.new(if S.BarriersAs == "MeshPart" then "MeshPart" else "Part")
			p.Name = "LaneBarrier"
			p.Anchored = true
			p.CanTouch = false
			p.TopSurface = Enum.SurfaceType.Smooth
			p.BottomSurface = Enum.SurfaceType.Smooth
			Materials.paint(p, "BarrierMaterial")
			p.Color = toColor(S.BarrierColor)
			local size = Vector3.new(w, h + sink, 1)
			p.Size = size
			lanes.barrier = {
				strips = { {
					base = p, x = 0, y = h - (h + sink) / 2, rot = CFrame.identity, size = size, axis = 3, yAxis = 2, thicken = true,
					tile = false, lo = -w / 2, hi = w / 2,
				} },
				repeats = {}, lo = -w / 2, hi = w / 2, width = w, length = 1, pullBack = 3 * Tuning.LEVEL_STEP,
				inset = Tuning.LEVEL_STEP, rigid = true,
			}
		end
		sources.lanes = lanes
	end
	return sources
end

return {
	assetUri = assetUri,
	finishBase = finishBase,
	partBase = partBase,
	prepareSources = prepareSources,
}
