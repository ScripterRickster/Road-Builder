--[[
	PluginRef: the running Plugin object (the main script's `plugin`), for the modules that use it. The main script
	sets it before it requires any other module.
]]

return { plugin = nil :: any }
