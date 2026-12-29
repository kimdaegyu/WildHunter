--!strict
-- Studio-normalized models at their current size (1x). See docs/references/environment-baseline.
-- Centers and full dimensions in pivot-local studs. Rotation is about +Y in radians.
export type Box = { x: number, y: number, z: number, w: number, h: number, d: number, yaw: number }
export type Profile = {
	boxes: { Box },
	span: number?,
	deckWidth: number?,
	deckY: number?,
	yawFix: number?,
	endInset: number?,
}

local EnvironmentProfiles = {}

local function box(x: number, y: number, z: number, w: number, h: number, d: number, yaw: number?): Box
	return { x = x, y = y, z = z, w = w, h = h, d = d, yaw = yaw or 0 }
end

local function sides(x: number, w: number, h: number, d: number): Profile
	return { boxes = { box(-x, h / 2, 0, w, h, d), box(x, h / 2, 0, w, h, d) } }
end

local function fountainPedestals(): Profile
	local boxes: { Box } = {
		-- Central giant ice crystal spire (WH06_66EEFFIce + glowing crystal base)
		box(0, 4.75, 0, 7.6, 9.5, 7.6),
	}
	local radius = 18.8
	for i = 0, 7 do
		local angle = i * (math.pi / 4)
		local x = math.cos(angle) * radius
		local z = math.sin(angle) * radius
		table.insert(boxes, box(x, 3.4, z, 4.2, 6.8, 4.2, -angle))
	end
	return { boxes = boxes }
end

-- All five top slabs run from -9 to +9 along Z. Only the rails and posts are solid.
local function bridge(width: number, inset: number, postX: number, postWidth: number, railHeight: number): Profile
	local p = sides(postX, postWidth, railHeight, 18)
	p.span = 18
	p.deckWidth = width
	p.deckY = 0
	p.yawFix = 0
	p.endInset = inset
	return p
end

local profiles: { [string]: Profile } = {
	Env_Bridge_Zone1_Timber = bridge(10.64, 2, 5, 2, 2.86),
	Env_Bridge_Zone2_MossStone = bridge(9.3, 1.68, 5.13, 1.66, 3.26),
	Env_Bridge_Zone3_RopeSandstone = bridge(9, 1.69, 5, 1.68, 3.1),
	Env_Bridge_Zone4_IronChain = bridge(8.92, 1.625, 5.14, 1.61, 2.53),
	Env_Bridge_Zone5_CrystalArch = bridge(9.3, 1.615, 5.14, 1.55, 2.46),

	-- Colosseum is a separate import. The other four share a 7.6 x 12.9 footing.
	Env_BossColosseumGate = sides(12.13, 9.53, 19.55, 12.95),
	Env_BossGate_Zone2_Mire = sides(13, 7.6, 18.3, 12.9),
	Env_BossGate_Zone3_Canyon = sides(13, 7.6, 18.3, 12.9),
	Env_BossGate_Zone4_Volcanic = sides(13, 7.6, 18.3, 12.9),
	Env_BossGate_Zone5_Frost = sides(13, 7.6, 18.3, 12.9),

	Env_PineTree_A = { boxes = { box(0.723, 3.354, 0.116, 2.569, 6.708, 2.378) } },
	Env_PineTree_B = { boxes = { box(0.594, 4.599, -0.151, 2.796, 9.198, 2.606) } },
	Env_BoulderCluster_A = {
		boxes = {
			box(0.43, 2.48, 0.30, 6.7, 4.96, 6.2),
			box(-3.22, 1.44, -1.68, 3.5, 2.88, 4),
			box(3.32, 1.04, 1.76, 3.4, 2.08, 3.4),
		},
	},
	Env_BoulderCluster_B = {
		boxes = {
			box(-0.14, 4.44, 0, 5.2, 8.88, 5.5),
			box(-2.73, 2.08, 0.94, 3.8, 4.16, 3.6),
			box(3.13, 1.34, -1.03, 3, 2.68, 3),
		},
	},
	Env_Mire_Props = {
		boxes = {
			box(1.4, 3, -0.47, 5.12, 6, 5.04),
			box(-2.596, 4.5, 0.111, 2.9, 9, 2.9),
			box(-5.096, 2.385, 2.111, 1.53, 4.77, 1.53),
		},
	},
	Env_Canyon_Props = {
		boxes = {
			box(2.626, 1.05, 0, 6, 2.1, 6),
			box(2.626, 7, 0, 4, 9.8, 4),
			box(-2.974, 5, 0, 1.88, 10, 1.88),
		},
	},
	Env_Volcanic_Props = {
		boxes = {
			box(-5.17, 4.6, -1.38, 6.1, 9.2, 4.1),
			box(-0.247, 5.6, -2.857, 4.02, 11.2, 2.57),
			box(1.824, 1.1, 0.143, 6.8, 2.2, 6.8),
		},
	},
	Env_Frost_Props = {
		boxes = {
			box(2.36, 4.215, 0.105, 2.37, 8, 2.5),
			box(-4.19, 4.1, 1.21, 5.7, 8.2, 3.6),
			box(-0.77, 3.6, 3.105, 3.23, 7.2, 1.81),
		},
	},

	Env_Lobby_GardenPlanter = { boxes = { box(0, 1.25, 0, 8, 2.5, 8) } },
	Env_BrazierPillar = { boxes = { box(0, 3.6, 0, 4.3, 7.2, 4.3) } },
	Env_GymBannerPost = {
		boxes = {
			box(0, 0.9, 0, 4.02, 1.8, 2.4),
			box(1.39, 5.47, -0.14, 0.81, 7.34, 0.82),
		},
	},
	Env_LegoLanternPost = { boxes = {
		box(0, 0.65, 0, 2.2, 1.3, 2.2),
		box(0, 3.9, 0, 0.85, 5.2, 0.85),
	} },
	Env_GymRack_Props = {
		boxes = {
			box(1.2, 2.9, 0, 7.52, 5.8, 3.91),
			box(-3.84, 0.55, -0.66, 2.32, 1.1, 2.44),
		},
	},
	Env_EliteTotem_Dumbbell = { boxes = {
		box(0, 1.4, 0, 7, 2.8, 7),
		box(0, 5.85, 0, 10, 6.1, 4),
	} },
	Env_BuffShrine_Protein = { boxes = {
		box(0, 1.4, 0, 7, 2.8, 7),
		box(0, 5.44, 0, 4.5, 5.28, 4.5),
	} },
	Env_B15_PomeranianCrownMonument = { boxes = {
		box(0, 1, 0, 15, 2, 15),
		box(0, 4, 0, 13, 4, 13),
	} },

	-- 1 central crystal spire + 8 outer pedestals; ~10.2-stud gaps keep the blue pool walkable.
	Env_Lobby_BluePortalFountain = fountainPedestals(),
	Env_PortalAltar = {
		boxes = {
			box(-12.626, 5.734, -12.626, 3.6, 11.468, 3.6, math.pi / 4),
			box(12.626, 5.734, -12.626, 3.6, 11.468, 3.6, math.pi / 4),
			box(-12.626, 5.734, 12.626, 3.6, 11.468, 3.6, math.pi / 4),
		},
	},
	Env_Lobby_GuildPavilion = sides(12, 5, 16, 15),
	Env_DungeonWarpGate = {
		boxes = {
			box(0, 0.425, 0, 12.6, 0.85, 12.6),
			box(0, 4.1, 0, 4.6, 6.6, 4.6),
		},
	},
}

for _, p in profiles do
	for _, b in p.boxes do
		table.freeze(b)
	end
	table.freeze(p.boxes)
	table.freeze(p)
end

function EnvironmentProfiles.get(name: string): Profile?
	return profiles[name]
end

return EnvironmentProfiles
