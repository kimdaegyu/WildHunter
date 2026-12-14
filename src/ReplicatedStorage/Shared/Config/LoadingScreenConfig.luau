--!strict
-- Drop-in image slots and timing settings for the first-entry Loading Screen.
-- Set BACKGROUND_IMAGE_ID / LOGO_IMAGE_ID to "rbxassetid://<id>" once artwork is uploaded.

local LoadingScreenConfig = {
	BACKGROUND_IMAGE_ID = "", -- Fullscreen loading art (optional; dark gradient fallback when empty)
	LOGO_IMAGE_ID = "", -- Top-center game title logo (optional; styled text title fallback when empty)
	PRELOAD_ANIMATIONS = true, -- Also preload valid Animation clips under ReplicatedStorage/Animations
	TIMEOUT_SEC = 12, -- Hard upper bound so slow/failed CDN assets never trap the player
	MIN_DISPLAY_SEC = 0.6, -- Prevents single-frame flicker when assets are already cached locally
	FADE_OUT_SEC = 0.4, -- Smooth transition into the 1F Lobby
	BATCH_SIZE = 6, -- Assets per ContentProvider:PreloadAsync batch for live progress bar updates
	DISPLAY_ORDER = 1000, -- Renders above all HUD ScreenGuis
}

return LoadingScreenConfig
