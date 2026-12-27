-- Names for things in the room. GetObjectName, GetDoorInfo and the name tables are adapted from
-- HadesIIAccess by Amin Trichine (MIT), which credits Lirin's Blind_Accessibility for the door logic.
local M = {}

-- Plays a sound from a point given as an offset from the player.
local markers = {}
function M.soundAt(name, sound, x, y)
	local hero = CurrentRun.Hero.ObjectId
	if not markers[name] or not IdExists({ Id = markers[name] }) then
		markers[name] = SpawnObstacle({ Name = "InvisibleTarget", DestinationId = hero, Group = "Scripting" })
	end
	Teleport({ Id = markers[name], DestinationId = hero, OffsetX = x, OffsetY = y })
	PlaySound({ Name = sound, Id = markers[name], ManagerCap = 100 })
end
-- Rooms reuse id numbers.
function M.forgetMarkers() markers = {} end

local STATIC_NAMES = {
	[800667] = "Sun Moon Time Sculpture", [558096] = "ResourceShopScreen_Title", [590506] = "Bartender",
	[589467] = "GameStatsScreen_Title", [589466] = "RunHistoryScreen_Title", [738510] = "Cosmetic_MusicPlayer",
	[583652] = "Mailbox", [558175] = "GhostAdminScreen_Title", [560662] = "QuestLogScreen_Title",
	[560614] = "CosmeticsShopScreen_Title", [589481] = "HotSprings", [391697] = "Training grounds",
	[742624] = "Fountain", [741514] = "Fountain bench", [738444] = "Cosmetic_Aquarium",
	[800527] = "Sun Moon Time Sculpture", [567567] = "Tree of Life", [800741] = "Taverna",
	[589766] = "Altar of Ashes", [558210] = "WeaponShopScreen_Title", [421320] = "Keepsakes",
	[561146] = "BountyLogScreen_Title", [589694] = "Shrine", [587351] = "Bench", [587424] = "Bench",
	[589801] = "Skelly statue", [589804] = "Skelly statue", [589803] = "Skelly statue",
	[420947] = "BiomeF", [558268] = "BiomeN", [555784] = "BiomeN", [421119] = "Hub", [488298] = "Room exit",
	[558335] = "GardenPlots", [558337] = "GardenPlots", [583643] = "GardenPlots", [583642] = "GardenPlots",
	[583640] = "GardenPlots", [583641] = "GardenPlots", [561454] = "ShadeMerc", [310036] = "Bed",
	[741588] = "Mirror of Night", [420896] = "Exit", [812338] = "North western exit",
	[811664] = "North eastern exit", [816416] = "ResourceShopScreen_Title", [664746] = "Pylon gate",
	[690973] = "Steering Wheel", [744068] = "Hut door", [744056] = "Pig pen", [776127] = "Door",
}

local REPLACEMENTS = {
	GiftRack = "Keepsakes", HealDropMinor = "HealDrop", HealDropMinor_Hound = "HealDrop",
	ManaDropMinorHound = "ManaItem_Hound", StoreRewardRandomStack = "RandomPom", SecretDoor = "HealthGate",
	ShovelPoint = "DiggingPoint", MetaFabricDrop = "MetaFabric", EphyraZoomObject = "ZoomOutObject",
	CharonPointsDrop = "CharonPoints", TrashPointsDrop = "TrashPoints", CardUpgradePointsDrop = "CardUpgradePoints",
	FamiliarPointsDrop = "FamiliarPoints", GemPointsDrop = "GemPoints",
}

-- Enemies the game leaves out of auto-aim, so its own search skips them.
local TARGETS = {
	SoulPylon = "Soul pylon", BattleStandard = "Battle standard", BattleStandardChronos = "Battle standard",
	BeamTrap = "Beam trap",
}

-- The last two attack but can never be hurt.
local TRAPS = {
	SteamTrap = "Steam vent", SteamWallTrap = "Steam vent", SteamCubeFused = "Steam block, bursts when hit",
	MiasmaGeyser = "Miasma geyser", BrambleTrap = "Brambles", BrambleTrapBush = "Brambles", ThornTree = "Thorn tree",
	SpikeTrap = "Spikes", SpikeTrapClockwork = "Spikes", GasTrapPassive = "Gas trap",
	BlastCubeFused = "Blast block, explodes when hit", FireBarrel = "Fire barrel, explodes when hit",
	FireBarrelShips = "Fire barrel, explodes when hit", OilPuddle = "Oil puddle", OilPuddle02 = "Oil puddle",
	OilPuddle03 = "Oil puddle", OilPuddle04 = "Oil puddle", TyphonEgg = "Typhon egg", TyphonEggLarge = "Large Typhon egg",
	TyphonMine = "Mine", TyphonTailMine = "Mine", BloodMine = "Mine", BloodMinePreFused = "Mine",
	LovesickHeart = "Heart mine", LovesickHeart_Elite = "Heart mine", GunBombUnit = "Bomb", EyeBomb = "Eye bomb",
	Eagle = "Eagle", TyphonHeadAdd = "Typhon's burrowing spawn",
}

-- Game text for each effect icon shown over an enemy.
local EFFECTS = {
	Blind = "Blind", Burn = "Burn", Root = "Root", Weak = "Weak", Rend = "Rend", Amplify = "Echo",
	Froth = "KnockbackAmplify", PoseidonWet = "DelayedKnockback", DamageShare = "Link", Poison = "DamageOverTime",
}

local ROOM_OBJECTS = {
	{ "WellShop", "WellShop_Title" }, { "SurfaceShop", "SurfaceShop_Title" },
	{ "SellTraitShop", "SellTraitShop" }, { "MetaRewardStand", "ShrinePointReward" },
}

local function display(id)
	if not HasDisplayName({ Text = id }) then return logic.words(id) end
	return logic.clean(GetDisplayName({ Text = id, IgnoreIcons = true }) or id)
end

local function rewardName(name)
	if name:find("Mixer.*Drop") or not HasDisplayName({ Text = name }) then name = name:gsub("Drop$", ""):gsub("Upgrade$", "") end
	return display(name)
end

local function obstacle(id) return (MapState.ActiveObstacles or {})[id] or {} end

local function objectName(id)
	if STATIC_NAMES[id] then return display(STATIC_NAMES[id]) end
	local room = CurrentRun.CurrentRoom or {}
	for _, entry in ipairs(ROOM_OBJECTS) do
		if room[entry[1]] and room[entry[1]].ObjectId == id then return display(entry[2]) end
	end
	local name = GetName({ Id = id }) or "Unknown"
	if room.ChallengeSwitch and room.ChallengeSwitch.ObjectId == id then
		local challenge = room.ChallengeSwitch.Name or ""
		return display(challenge:match("^EliteChallengeSwitch") or challenge:match("^PerfectClearChallengeSwitch") or "ChallengeSwitch")
	end
	if name:find("^HealthFountain") then return display("Fountain") end
	if name:find("^ArachneCocoon") then return "Cocoon" end
	if name == "LobAmmoPack" then return "Skull shell" end
	if TARGETS[name] or TRAPS[name] then return display(TARGETS[name] or TRAPS[name]) end
	-- The Mourning Fields lock each reward in a cage, with a fight to open it.
	local caged = obstacle(id).RewardId
	if caged then return "Reward cage, " .. objectName(caged) end
	local kit = (MapState.WeaponKits or {})[id] or (MapState.FamiliarKits or {})[id]
	if kit and kit.Name then return display(kit.Name) end
	return rewardName(REPLACEMENTS[name] or name)
end

local function doorRewards(door, room, encounter)
	if room.CageRewards then
		local names = {}
		for _, cage in ipairs(room.CageRewards) do names[#names + 1] = cage.ForceLootName or cage.RewardType end
		return names
	end
	local reward = encounter.RewardType or door.ChosenRewardType or room.ChosenRewardType
	if reward == "Devotion" then return { encounter.LootAName, encounter.LootBName } end
	local offered = CurrentRun.CurrentRoom.OfferedRewards and CurrentRun.CurrentRoom.OfferedRewards[door.ObjectId]
	if offered then return { offered.ForceLootName or offered.Type } end
	return { encounter.LootName or encounter.ForceLootName or (reward == "Loot" and (door.ForceLootName or room.ForceLootName)) or reward }
end

local PREVIEW_NAMES = {
	RoomRewardSubIcon_Boss = "Boss", RoomElitePreview4 = "Boss",
	RoomRewardSubIcon_Miniboss = "MiniBoss", RoomElitePreview2 = "MiniBoss",
}

local function doorInfo(door)
	local room = door.Room
	if not room then return "locked" end
	local encounter = door.Encounter or room.Encounter or {}
	local parts = { "Exit" }
	local countdown = (room.RewardPreviewOverride or ""):match("^ClockworkCountdown(%d+)")
	if countdown then
		parts[#parts + 1] = "Chronos countdown, " .. countdown .. " to go"
	elseif door.HideRewardPreview or HasHeroTraitValue("HiddenRoomReward") then
		parts[#parts + 1] = "reward hidden"
	elseif door.Name == "EphyraExitDoorReturn" or door.ReturnToPreviousRoomName == "N_Hub" then
		parts[#parts + 1] = display("BiomeN")
	elseif door.RewardPreviewAnimName == "ShopPreview" then
		parts[#parts + 1] = display("UseStore")
	else
		if room.Name and room.Name:find("Story") then parts[#parts + 1] = "story encounter" end
		if room.Name and room.Name:find("Reprieve") then parts[#parts + 1] = "reprieve" end
		for _, name in pairs(doorRewards(door, room, encounter)) do
			if name ~= "Story" then parts[#parts + 1] = rewardName(name) end
		end
	end
	local preview = (room.RewardOverrides or {}).RewardPreviewIcon or encounter.RewardPreviewIcon or room.RewardPreviewIcon
	if preview then parts[#parts + 1] = PREVIEW_NAMES[preview] and display(PREVIEW_NAMES[preview]) or "elite" end
	if door.HealthCost and door.HealthCost ~= 0 then
		parts[#parts + 1] = "costs " .. math.abs(door.HealthCost) .. " health"
	end
	if not door.ReadyToUse then parts[#parts + 1] = "not open yet" end
	return logic.join(parts, #parts)
end

local function itemCost(id)
	local item = (MapState.ActiveObstacles or {})[id] or (LootObjects or {})[id]
	local parts = {}
	for resource, amount in pairs(item and item.ResourceCosts or {}) do
		if amount > 0 then parts[#parts + 1] = "costs " .. amount .. " " .. display(resource) end
	end
	return logic.join(parts, #parts)
end

function M.door(id)
	return (MapState.OfferedExitDoors or {})[id] or (MapState.ShipWheels or {})[id]
end

function M.name(id)
	local door = M.door(id)
	return door and doorInfo(door) or objectName(id)
end

local function condition(unit)
	local parts, stacks = {}, {}
	if (unit.HealthBuffer or 0) > 0 then parts[1] = math.ceil(unit.HealthBuffer) .. " armor" end
	if (unit.HitShields or 0) > 0 then
		parts[#parts + 1] = unit.HitShields .. (unit.HitShields == 1 and " hit shield" or " hit shields")
	end
	for effect, count in pairs(unit.ActiveEffects or {}) do
		local icon = (EffectData[effect] or {}).DisplaySuffix
		if EFFECTS[icon] then stacks[icon] = (stacks[icon] or 0) + count end
	end
	for icon, count in pairs(stacks) do
		parts[#parts + 1] = display(EFFECTS[icon]) .. (count > 1 and " " .. count or "")
	end
	return logic.join(parts)
end

function M.describe(id)
	local heroId = CurrentRun.Hero.ObjectId
	local unit = ActiveEnemies[id]
	local parts = { M.name(id), itemCost(id), "", "" }
	if unit and unit.MaxHealth and unit.MaxHealth > 0 and not unit.HideHealthBar and M.isEnemy(id) then
		parts[3] = condition(unit)
		parts[4] = math.ceil(100 * unit.Health / unit.MaxHealth) .. " percent health"
	end
	local cocoon = M.cocoon(id)
	if cocoon then parts[3] = cocoon.HealthTicks .. (cocoon.HealthTicks == 1 and " hit" or " hits") .. " to break" end
	local steps = math.floor(GetDistance({ Id = heroId, DestinationId = id }) / 100 + 0.5)
	parts[5] = logic.direction(GetAngleBetween({ Id = heroId, DestinationId = id })) .. " " .. steps
	return logic.join(parts, 5)
end

local function sortedByDistance(ids)
	local heroId, distance, list = CurrentRun.Hero.ObjectId, {}, {}
	for id in pairs(ids) do
		if id ~= heroId and IdExists({ Id = id }) then
			distance[id] = GetDistance({ Id = heroId, DestinationId = id })
			list[#list + 1] = id
		end
	end
	table.sort(list, function(a, b) return distance[a] < distance[b] end)
	return list, distance
end

function M.isEnemy(id)
	return M.enemySet()[id] == true
end

function M.enemySet(range)
	local set = {}
	for _, id in pairs(GetClosestIds({ Id = CurrentRun.Hero.ObjectId, DestinationName = "EnemyTeam", IgnoreSelf = true,
		IgnoreInvulnerable = true, IgnoreHomingIneligible = true, Distance = range or 9999 }) or {}) do
		local unit = ActiveEnemies[id]
		if unit and not unit.IsDead and (unit.Health or 0) > 0 then set[id] = true end
	end
	for id, unit in pairs(ActiveEnemies) do
		if TARGETS[unit.Name] and not unit.IsDead and (unit.Health or 0) > 0 and IdExists({ Id = id }) and not IsInvulnerable({ Id = id })
			and GetDistance({ Id = CurrentRun.Hero.ObjectId, DestinationId = id }) <= (range or 9999) then set[id] = true end
	end
	return set
end

function M.enemies(range)
	return sortedByDistance(M.enemySet(range))
end

-- Arachne's cocoons are obstacles, not enemies. Her combat rooms stay locked until the one hiding the reward is broken.
function M.cocoon(id)
	local found = obstacle(id)
	return (found.Name or ""):find("^ArachneCocoon") and found
end

function M.cocoons()
	local set = {}
	for id in pairs(MapState.ActiveObstacles or {}) do
		if M.cocoon(id) then set[id] = true end
	end
	return sortedByDistance(set)
end

function M.enemiesAndCocoons()
	local list = M.enemies()
	for _, id in ipairs((M.cocoons())) do list[#list + 1] = id end
	return list
end

-- With the Vow of Return, a slain enemy can leave an egg that hatches in five seconds unless you use it.
function M.eggs()
	local set = {}
	for id, unit in pairs(ActiveEnemies) do if unit.Name == "RespawnEgg" then set[id] = true end end
	return sortedByDistance(set)
end

-- What the Argent Skull has fired and not yet picked up.
function M.shells()
	local set = {}
	for _, id in pairs(GetIdsByType({ Name = "LobAmmoPack" }) or {}) do set[id] = true end
	return sortedByDistance(set)
end

-- Pools that cure poison, skipping any that are on cooldown or destroyed.
function M.poisonCures()
	local set = {}
	for _, id in pairs(GetIdsByType({ Name = "PoisonCure" }) or {}) do
		if IdExists({ Id = id }) and IsUseable({ Id = id }) then set[id] = true end
	end
	return sortedByDistance(set)
end

function M.traps()
	local set = {}
	for id, unit in pairs(ActiveEnemies) do if TRAPS[unit.Name] and not unit.IsDead then set[id] = true end end
	return (sortedByDistance(set))
end

function M.exits()
	local set = {}
	for id in pairs(MapState.OfferedExitDoors or {}) do set[id] = true end
	for id in pairs(MapState.ShipWheels or {}) do set[id] = true end
	return (sortedByDistance(set))
end

local function useable(wantRewards)
	local enemies, set = M.enemySet(), {}
	local function consider(id)
		if set[id] == nil and not enemies[id] and not M.door(id) and IdExists({ Id = id }) and IsUseable({ Id = id }) then
			local name = GetName({ Id = id }) or ""
			local isReward = (LootObjects or {})[id] ~= nil or LootData[name] ~= nil or ConsumableData[name] ~= nil
				or obstacle(id).RewardId ~= nil
			if isReward == wantRewards then set[id] = true end
		end
	end
	for id in pairs(LootObjects or {}) do consider(id) end
	for id in pairs(MapState.ActiveObstacles or {}) do consider(id) end
	for id in pairs(ActiveEnemies) do consider(id) end
	for _, id in ipairs((M.shells())) do consider(id) end
	for id in pairs(MapState.WeaponKits or {}) do consider(id) end
	for id in pairs(MapState.FamiliarKits or {}) do consider(id) end
	for id in pairs(STATIC_NAMES) do consider(id) end
	return (sortedByDistance(set))
end

function M.rewards() return useable(true) end
function M.others() return useable(false) end

return M
