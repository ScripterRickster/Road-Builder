--[[
	TrainPreview: The Train Preview window (AI Trains tab; a SamplePreview): the train or tram picked, on a piece of its track beside a platform, seen from where
	it shows best.

	(Not built yet: nothing opens it, and it isn't among the windows in Panel.)
]]

local TrainPreview: any = {}

-- (the settings whose lists show each choice pointed at, see the panel's choiceField)
TrainPreview.KEYS = { "TrainModel", "TramModel" }

return TrainPreview
