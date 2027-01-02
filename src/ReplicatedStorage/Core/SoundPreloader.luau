--!strict
-- SoundManager clones the typed probes owned by the current resource groups.
local Manager = require(script.Parent.ResourceManager)
local SoundPreloader = {}

function SoundPreloader.getTemplate(assetId: string): Sound?
	local probe = Manager.get("Sound", assetId)
	return if probe and probe:IsA("Sound") then probe else nil
end

function SoundPreloader.isPreloaded(): boolean
	local done, total = Manager.progress("Sound")
	return total > 0 and done == total
end

return SoundPreloader
