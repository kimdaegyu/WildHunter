--!strict
-- Studio Command Bar utility: measures published boss combat clip lengths and KeyframeMarkers
-- from ReplicatedStorage.Animations.Boss to keep Shared/Config/BossClipTimingConfig.luau in sync.
-- Read-only: does not modify any Studio instances.

local KeyframeSequenceProvider = game:GetService("KeyframeSequenceProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local bossFolder = ReplicatedStorage:FindFirstChild("Animations")
	and ReplicatedStorage.Animations:FindFirstChild("Boss")
if not bossFolder then
	warn("[ExportBossClipTimings] ReplicatedStorage.Animations.Boss not found")
	return
end

local lines = {}
local count = 0
for _, desc in ipairs(bossFolder:GetDescendants()) do
	if desc:IsA("Animation") and desc.AnimationId ~= "" then
		count += 1
		local ok, kfs = pcall(function()
			return KeyframeSequenceProvider:GetKeyframeSequenceAsync(desc.AnimationId)
		end)
		if ok and kfs then
			local maxTime = 0
			local markers = {}
			for _, kf in ipairs(kfs:GetKeyframes()) do
				if kf.Time > maxTime then
					maxTime = kf.Time
				end
				for _, m in ipairs(kf:GetMarkers()) do
					table.insert(markers, string.format("%s=%.3f", m.Name, kf.Time))
				end
			end
			table.sort(markers)
			table.insert(
				lines,
				string.format(
					"%s | len=%.3f | loop=%s | markers=[%s]",
					desc.Name,
					maxTime,
					tostring(kfs.Loop),
					table.concat(markers, ", ")
				)
			)
			kfs:Destroy()
		else
			table.insert(lines, string.format("%s | ERROR=%s", desc.Name, tostring(kfs)))
		end
		if count % 4 == 0 then
			task.wait()
		end
	end
end

table.sort(lines)
print("[ExportBossClipTimings]\n" .. table.concat(lines, "\n"))
