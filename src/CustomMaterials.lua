--[[
	CustomMaterials: Custom materials (MaterialVariants in MaterialService) for any Material setting: the Materials table
	(builtin, custom, forKey, paint). Unions and MarkingTexture add to it.
]]

local Config = require(script.Parent.Config)

local DEFAULTS = Config.DEFAULTS
local S = Config.S

-- Custom materials: any material setting can name a custom material (a MaterialVariant made in the Material Manager,
-- kept in MaterialService) instead of a built-in one. A built-in material's name always means the built-in material.
-- One table of functions (made in a function of its own: the script's main chunk has room for only so many locals):
--   builtin(name) = the built-in material of that name, or nil
--   custom() = every custom material in MaterialService (none named like a built-in one)
--   forKey(key) = the built-in material and MaterialVariant name ("" for none) for material setting key; a custom
--     material that can't be found falls back to the setting's default (with a warning, once: see Config.Output)
--   paint(p, key) = sets part p's material (and custom material) from material setting key
local Materials: any = (function(): any
		local MaterialService = game:GetService("MaterialService")
		local function builtin(name: string): any
		local ok, mat = pcall(function()
			return (Enum.Material :: any)[name]
		end)
		return if ok and typeof(mat) == "EnumItem" then mat else nil
	end
	local function custom(): { any }
		local found = {}
		pcall(function()
			for _, d in MaterialService:GetDescendants() do
				if d:IsA("MaterialVariant") and not builtin(d.Name) then
					table.insert(found, d)
				end
			end
		end)
		return found
	end
	local warned = {}
	local function forKey(key: string): (any, string)
		local name = S[key]
		local mat = builtin(name)
		if mat then
			return mat, ""
		end
		for _, v in custom() do
			if v.Name == name then
				return v.BaseMaterial, v.Name
			end
		end
		-- (written once a name, and only while warnings are written: turned on later, the next build tells of it)
		if not warned[name] and Config.Output.on.warnings then
			warned[name] = true
			Config.Output.warn(`no material or custom material (MaterialVariant in MaterialService) named '{name}', using {DEFAULTS[key]}.`)
		end
		return builtin(DEFAULTS[key]), ""
	end
	local function paint(p: any, key: string)
		local mat, variant = forKey(key)
		-- (the material first: a custom material only shows on a part in its base material)
		p.Material = mat
		p.MaterialVariant = variant
	end
	return { builtin = builtin, custom = custom, forKey = forKey, paint = paint }
end)()

return {
	Materials = Materials,
}
