if not isServer() then return end

AshenTwitchEvents = AshenTwitchEvents or {}
AshenTwitchEvents.sandboxSettings = {}
AshenTwitchEvents.server = {}
AshenTwitchEvents.server.EventList = {}
AshenTwitchEvents.server.JoinList = {}
require "ExpandedHelicopter02a_Presets"
require "ExpandedHelicopter09_EasyConfigOptions"

local Commands = {};
Commands.AshenTwitch = {}
Commands.AshenTwitch.Dfrag = function(source, args)
print("Triggered Dfrag command on server")
end

SERVER_SWITCH_STATE = true

-- Timed zombies spawned on the server, removed when their time is up.
-- Each batch: { endTime = ms, initiator = username, zombies = { {zombie=, id=}, ... } }
local timedBatches = {}

local function removeTimedZombies()
	local now = PZCalendar.getInstance():getTimeInMillis()
	for b = #timedBatches, 1, -1 do
		local batch = timedBatches[b]
		if now >= batch.endTime then
			local ids = {}
			for _, entry in ipairs(batch.zombies) do
				if AshenTwitchEvents.despawnTwitchZombie(entry) then
					table.insert(ids, entry.id)
				end
			end
			print("AshenTwitch: removed " .. #ids .. "/" .. #batch.zombies .. " timed zombies of " .. batch.initiator)
			-- the server can't notify clients of a Lua removal: tell them which ids to drop
			sendServerCommand("AshenTwitch", "RemoveZombies", { ids = ids, initiator = batch.initiator })
			table.remove(timedBatches, b)
		end
	end
	if #timedBatches == 0 then
		Events.EveryOneMinute.Remove(removeTimedZombies)
	end
end

-- Server Command Handle for Zed Spawn Event from Client
-- The server spawns the requested zombies (B42 MP: only the server can create zombies)
Commands.AshenTwitch.Zedspawn = function(source, args)
	local count = tonumber(args.ZedQ) or 1
	local z = tonumber(args.ZedZ) or source:getZ()
	local opts = { runner = args.runner == true, toothless = args.toothless == true }
	local zombies = AshenTwitchEvents.spawnTwitchZombies(args.ZedX, args.ZedY, z, count, opts, source)
	print("AshenTwitch Zedspawn: " .. #zombies .. "/" .. count .. " zombies for " .. source:getUsername()
		.. " runner=" .. tostring(opts.runner) .. " toothless=" .. tostring(opts.toothless)
		.. " timed=" .. tostring(args.timedZombies == true))

	-- tell every client about these zombies: whichever client owns them sets the chase
	-- (the owner runs the AI), and all of them mark toothless ones locally
	-- (noTeeth is not synced and the bite is decided by the owner, which can change)
	local ids = {}
	for _, entry in ipairs(zombies) do table.insert(ids, entry.id) end
	if #ids > 0 then
		sendServerCommand("AshenTwitch", "ZedspawnResult",
			{ ids = ids, target = source:getUsername(), toothless = opts.toothless })
	end

	if args.timedZombies and #zombies > 0 then
		local duration = tonumber(args.timedMs) or 19000
		table.insert(timedBatches, {
			endTime = PZCalendar.getInstance():getTimeInMillis() + duration,
			initiator = source:getUsername(),
			zombies = zombies,
		})
		Events.EveryOneMinute.Remove(removeTimedZombies)
		Events.EveryOneMinute.Add(removeTimedZombies)
	end
end

-- Server Command Handle for Animal Spawn Event from Client
-- The server will spawn the requested animal at the specified location
Commands.AshenTwitch.AnimalSpawn = function(source, args)
    local sourceId = source:getOnlineID();
	print("Animalspawn [".. sourceId .."] XY: ", args.AnimalX,args.AnimalY, args.AnimalZ)
	print("Animalspawn [".. sourceId .."] PlayerXY: ", source:getX(),source:getY())

-- Ottieni il quadrato (square) di destinazione
	local square = getCell():getGridSquare(args.AnimalX, args.AnimalY, args.AnimalZ)
    if square then
        -- Crea l'animale tramite l'AnimalSystem (B42)
        -- animalType può essere: "Cow", "Sheep", "Chicken", "Rabbit", "Pig"
		print(args.AnimalX, args.AnimalY, args.animalType)
		local animal = IsoAnimal.new(getCell(), args.AnimalX, args.AnimalY,  args.AnimalZ, args.animalType, args.animalBreed);
        
        -- Impostiamo il sesso su Maschio (true = maschio, false = femmina)
        -- In B42 il metodo specifico è setFemale(false)
        -- animal:setFemale(false)
        
        -- Assicuriamoci che sia adulto (i vitelli non sono tori)
        -- bull:setBaby(false)
        -- local animal = IsoAnimal.new(getCell(), args.AnimalX, args.AnimalY, 0, animalType)
		-- animal:getStats():setFear(1.0)
		animal:setWild(true)
        -- animal:getBehaviourHub():setAttackTarget(source)
		animal:getBehavior():goAttack(source)
        -- Aggiunge l'animale al mondo
        -- square:getObjects():add(bull)
        animal:addToWorld()
        
        print("Twitch Spawn: " .. args.animalType .. " spawnato a " .. args.AnimalX .. "," .. args.AnimalY)
    end
end

-- Server Command Handle for Air Event from Client
-- The server will spawn the requested air event at the specified location
Commands.AshenTwitch.AirEvent = function(source, args)
    local sourceId = source:getOnlineID();
--	onAirCommand("twitch-events","scheduleEvent",sourceID,args.Event)
	print("--TWEEVENT- AirEvent Triggered--" .. args.Event)
	local heli = getFreeHelicopter(args.Event)
	heli:launch(source,true)
end

local function isWhitelisted(username)
	for i=1,#AshenTwitchEvents.sandboxSettings.allowedUsers do
		if AshenTwitchEvents.sandboxSettings.allowedUsers[i] == username then
			return true
		end
	end
	return false
end

-- Server Command Handle for Handshake Event from Client
-- The server will validate the user and respond with sandbox settings
Commands.AshenTwitch.Handshake = function(source, args)
    local sourceId = source:getOnlineID();

	if args.state == "Request" then
		-- check if user is allowed to use commands
		local allowed = false
		args.sandbox = AshenTwitchEvents.sandboxSettings
		if not SERVER_SWITCH_STATE then
			-- server switch is off, no one is allowed
			args.state = "ServerDisabled"
			sendServerCommand(source, "AshenTwitch", "Handshake", args)
			return
		else
			allowed = isWhitelisted(args.initiator)
		end
		-- print("--TWEEVENT- Handshake REQUEST -- " .. tostring(allowed) .. " for " .. args.initiator)
		
		if allowed then
			args.initiatorID = sourceId
			-- insert args.EventsTable in EventList
			-- AshenTwitchEvents.server.EventList[args.initiator] = args.EventsTable
			-- broadcast the handshake to all clients:
			-- each client decides whether to perform it via its AcceptEvents option
			args.state = "Accepted"
			sendServerCommand("AshenTwitch", "Handshake", args)
		else
			-- send back a handshake denial
			args.state = "Denied"
			sendServerCommand(source, "AshenTwitch", "Handshake", args)
		end
	-- elseif args.state == "Join" then
	-- 	print("--TWEEVENT- Handshake JOIN -- " .. source:getUsername())
	-- 	AshenTwitchEvents.server.JoinList[source:getUsername()] = 1
	-- 	if AshenTwitchEvents.server.EventList[source:getUsername()] then
	-- 		-- send back a handshake
	-- 		args.state = "Accepted"
	-- 		sendServerCommand("AshenTwitchEvents", "Handshake", args)
	-- 	end
	end
end

-- Server Command Handle for Revive Zombies Event from Client
-- The server will revive corpses in a specified range around the player
Commands.AshenTwitch.ReviveZombies = function(source, args)
	local event = args
	-- set default range if not provided
    local range = event.range or 10
    local player = source
	-- get player position
    local px, py, pz = player:getX(), player:getY(), player:getZ()
    local cell = player:getCell()
	local args = {}
	args.revivedCount = 0
	args.message = ''
	args.player = player:getUsername()
    for dx = -range, range do
        for dy = -range, range do
            local square = cell:getGridSquare(px + dx, py + dy, pz)
            if square then
                local corpses = square:getDeadBodys()
                for i = 0, corpses:size() - 1 do
                    local corpse = corpses:get(i)
                    if not corpse:isSkeleton() then
                        corpse:setReanimateTime(getGameTime():getWorldAgeHours() + (3 / 3600)) -- Reanimate in 3 seconds
                        print("Reviving corpse at (" .. square:getX() .. ", " .. square:getY() .. ", " .. square:getZ() .. ")")
						args.revivedCount = args.revivedCount + 1
                    end
                end
            end
        end
    end

	-- prepare the message for the client
	if args.revivedCount == 0 then
		args.message = 'Mi spiace ' .. event.Viewer .. ' non ci sono corpi a terra! [' .. event.range .. ' tiles]'
	else
		args.message = event.Viewer .. ' ne resuscita ' .. args.revivedCount .. '! [' .. event.range .. ' tiles]'
	end
	sendServerCommand(source, "AshenTwitch", "ReviveResult", args)
end

-- Server Command Handle for Ring of Fire Event from Client
-- The server will create a ring of fire around the player
Commands.AshenTwitch.RingofFire = function(source, args)
	local event = args
	-- set default radius and points if not provided
	local radius = event.radius or 10
	-- set default points if not provided
    local points = event.points or 15
	local player = source
    if not player then return end

    local playerX = math.floor(player:getX())
    local playerY = math.floor(player:getY())
    local playerZ = math.floor(player:getZ())

    local angleStep = 360 / points
    local seenTiles = {}

    for i = 0, points - 1 do
        local angle = i * angleStep
        local radian = math.rad(angle)
        local tileX = math.floor(playerX + radius * math.cos(radian))
        local tileY = math.floor(playerY + radius * math.sin(radian))
        local key = tileX .. "," .. tileY

        
        if not seenTiles[key] then
            seenTiles[key] = true
            local square = getCell():getGridSquare(tileX, tileY, playerZ)
            if square then
                
                pcall(function()
                    -- square:explode()
					IsoFireManager.StartFire(getCell(), square, true, 100, 500)
					-- IsoFireManager.explode(getCell(), square, 100)
                end)
            end
        end
    end
end

-- Server Command Handle for Create Gift Item Event from Client
-- The server will create the requested item in the player's inventory
Commands.AshenTwitch.CreateGiftItem = function(source, args)
	local player = source
	local inv = player:getInventory()
    if not player then return end

	-- generate item
	local item = inv:AddItem(args.item)
	-- validate item added
	sendAddItemToContainer(inv, item)
	-- sends feedback to client
	args.player = player:getUsername()
	sendServerCommand(source, "AshenTwitch", "GiftResult", args)
end

-- Server Command Handle for Set Stat Event from Client
-- The server will set the specified stat to the desired level for the player
Commands.AshenTwitch.SetStat = function(source, args)
	local event = args
	local player = source
	-- get player stats
	local stats = player:getStats()
	-- get stat enum
	local statEnum = CharacterStat[args.stat]
    if not player then return end
	-- print("Setting stat " .. args.stat .. " to level " .. args.level .. " for player " .. player:getUsername())
	-- set the stat level
	stats:set(statEnum, args.level)
end

-- Temporary traits. B42: traits changed on the server are not sent to the
-- client by themselves, sendSyncPlayerFields with the traits flag does it.
-- End times live in global ModData (saved with the world), keyed by username
-- and trait, so they survive reconnects and server restarts.
local SYNC_TRAITS = 0x02 -- SyncPlayerFieldsPacket.PF_Traits
local TEMP_TRAITS_KEY = "AshenTwitchTempTraits"

-- Kahlua has no next(): emptiness check with pairs
local function isEmpty(t)
	for _ in pairs(t) do return false end
	return true
end

local function setPlayerTrait(player, traitName, add)
	local trait = CharacterTrait[traitName]
	if not trait then return false end
	if add then
		player:getCharacterTraits():add(trait)
	else
		player:getCharacterTraits():remove(trait)
	end
	sendSyncPlayerFields(player, SYNC_TRAITS)
	return true
end

-- getPlayerFromUsername only searches the client list: on the server use getOnlinePlayers
local function findOnlinePlayer(username)
	local players = getOnlinePlayers()
	if not players then return nil end
	for i = 0, players:size() - 1 do
		local player = players:get(i)
		if player:getUsername() == username then return player end
	end
	return nil
end

-- runs every in-game minute: removes expired traits from online players
-- (offline players keep the entry and lose the trait when they are back)
local function checkTempTraits()
	local store = ModData.getOrCreate(TEMP_TRAITS_KEY)
	if isEmpty(store) then return end
	local now = PZCalendar.getInstance():getTimeInMillis()
	local emptyUsers = {}
	for username, traits in pairs(store) do
		local player = findOnlinePlayer(username)
		if player and not player:isDead() then
			local expired = {}
			for traitName, endMs in pairs(traits) do
				if tonumber(endMs) == nil or endMs <= now then
					table.insert(expired, traitName)
				end
			end
			for _, traitName in ipairs(expired) do
				traits[traitName] = nil
				setPlayerTrait(player, traitName, false)
				print("AshenTwitch: removed temporary trait " .. traitName .. " from " .. username)
				sendServerCommand(player, "AshenTwitch", "TraitRemoved", { trait = traitName })
			end
		end
		if isEmpty(traits) then table.insert(emptyUsers, username) end
	end
	for _, username in ipairs(emptyUsers) do store[username] = nil end
end
Events.EveryOneMinute.Add(checkTempTraits)

-- Server Command Handle for Add Trait Event from Client
-- args.trait = CharacterTrait name, args.minutes = duration (temporary trait)
Commands.AshenTwitch.AddTrait = function(source, args)
	if not setPlayerTrait(source, args.trait, true) then
		print("AshenTwitch: unknown trait " .. tostring(args.trait))
		return
	end
	local minutes = tonumber(args.minutes)
	if minutes and minutes > 0 then
		local store = ModData.getOrCreate(TEMP_TRAITS_KEY)
		local username = source:getUsername()
		store[username] = store[username] or {}
		store[username][args.trait] = PZCalendar.getInstance():getTimeInMillis() + minutes * 60000
		print("AshenTwitch: temporary trait " .. args.trait .. " for " .. minutes .. " min on " .. username)
	end
end

-- Server Command Handle for Remove Trait Event from Client
Commands.AshenTwitch.RemoveTrait = function(source, args)
	local store = ModData.getOrCreate(TEMP_TRAITS_KEY)
	local traits = store[source:getUsername()]
	if traits then traits[args.trait] = nil end
	setPlayerTrait(source, args.trait, false)
end

-- Server Command Handle for Forward Message Event from Client
-- The server will forward a message to all clients
Commands.AshenTwitch.ForwardMessage = function(source, args)
	sendServerCommand("AshenTwitch", "ForwardMessage", args)
end

AshenTwitchEvents.server.fetchSandboxVars = function()
	local helpString = SandboxVars.AshenTwitchEvents.HelpTheStreamer
	-- this is a string containing item names, separated by ;
	-- we neet to split it into a table
	AshenTwitchEvents.sandboxSettings.HelpTheStreamer = {}
	for item in helpString:gmatch("([^;]+)") do
		table.insert(AshenTwitchEvents.sandboxSettings.HelpTheStreamer, item)
	end

	-- repeat for other settings
	local trollString = SandboxVars.AshenTwitchEvents.TrollTheStreamer
	AshenTwitchEvents.sandboxSettings.TrollTheStreamer = {}
	for item in trollString:gmatch("([^;]+)") do
		table.insert(AshenTwitchEvents.sandboxSettings.TrollTheStreamer, item)
	end
	
	local aireventsString = SandboxVars.AshenTwitchEvents.TWE_Airevents
	AshenTwitchEvents.sandboxSettings.TWE_Airevents = {}
	for item in aireventsString:gmatch("([^;]+)") do
		table.insert(AshenTwitchEvents.sandboxSettings.TWE_Airevents, item)
	end

	local traitsString = SandboxVars.AshenTwitchEvents.TWETraitsTable
	AshenTwitchEvents.sandboxSettings.TWETraitsTable = {}
	for item in traitsString:gmatch("([^;]+)") do
		table.insert(AshenTwitchEvents.sandboxSettings.TWETraitsTable, item)
	end

	local allowedString = SandboxVars.AshenTwitchEvents.allowedUsers
	AshenTwitchEvents.sandboxSettings.allowedUsers = {}
	for item in allowedString:gmatch("([^;]+)") do
		table.insert(AshenTwitchEvents.sandboxSettings.allowedUsers, item)
	end
end

-- set server switch state from client request
Commands.AshenTwitch.ToggleServerSwitch = function(source, args)
	if args.action == "on" then
		SERVER_SWITCH_STATE = true
	elseif args.action == "off" then
		SERVER_SWITCH_STATE = false
	end
	-- print("AshenTwitchEvents Server Switch State changed to -> " .. tostring(SERVER_SWITCH_STATE) .. " by " .. source:getUsername())
	-- broadcast new state to all clients
	sendServerCommand("AshenTwitch", "serverSwitchState", { serverSwitchState = SERVER_SWITCH_STATE })
end

-- return SERVER_SWITCH_STATE to the requesting client
Commands.AshenTwitch.RequestServerSwitchState = function(source, args)
	-- print("AshenTwitchEvents Server sending switch state -> " .. tostring(SERVER_SWITCH_STATE) .. " to " .. source:getUsername())
	sendServerCommand(source, "AshenTwitch", "serverSwitchState", { serverSwitchState = SERVER_SWITCH_STATE })
end

Commands.AshenTwitch.ZombieModifier = function(source, args)
	local player = source
	if not player then return end

	local zombieList = player:getCell():getZombieList()
	local zombie
	local amount = zombieList:size()
	if amount == 0 then return false end

	local counter = 0

	if args.type == 1 then
		-- weaken zombies
		for i=0, zombieList:size()-1 do
			if GetZombieDistance(zombieList:get(i), player) <= args.range then
				counter = counter + 1
				zombie = zombieList:get(i)
				print("Original health of zombie: " .. tostring(zombie:getHealth()))
				print("is remote zombie: " .. tostring(zombie:isRemoteZombie()))
				zombie:setHealth(args.health * zombie:getHealth())
				-- set max health too
				-- zombie:setMaxHealth(args.health * zombie:getMaxHealth())
				print("Modified zombie health at distance: " .. tostring(GetZombieDistance(zombieList:get(i), player)))
				print("New health of zombie: " .. tostring(zombie:getHealth()))
			-- else
			-- 	print("Zombie out of range: " .. tostring(GetZombieDistance(zombieList:get(i), player)))
			end
		end
		print("Modified " .. tostring(counter) .. " zombies around player " .. player:getUsername())
	elseif args.type == 2 then
		-- teleport zombies around the player
		local x, y, z, tile
		local cell = player:getCell()
		for i=0, zombieList:size()-1 do
			zombie = zombieList:get(i)
			x = player:getX() + ZombRand(-10,10)
			y = player:getY() + ZombRand(-10,10)
			z = player:getZ()
			tile = cell:getGridSquare(x,y,z)
			if tile then
				zombie:setX(x)
				zombie:setY(y)
				zombie:setZ(z)
				zombie:setTarget(player)
			end
		end
	elseif args.type == 3 then
		-- fast zombies
		for i=0, zombieList:size()-1 do
			zombie = zombieList:get(i)
			zombie:setSpeed(zombie:getSpeed() * 1.5)
		end
	elseif args.type == 4 then
		-- slow zombies
		for i=0, zombieList:size()-1 do
			zombie = zombieList:get(i)
			zombie:setSpeed(zombie:getSpeed() * 0.5)
		end
	end
end

Commands.AshenTwitch.RequestWhitelistState = function(source, args)
	local whitelisted = isWhitelisted(source:getUsername())
	sendServerCommand(source, "AshenTwitch", "whitelistState", { whitelisted = whitelisted })
end

local function initServer()
    AshenTwitchEvents.server.fetchSandboxVars()
end

-- Client Messages Dispatcher
-- Receives messages from Client and dispatch to the correct Command Handler
local onClientCommand = function(module, command, source, args) -- Events Constructor.
	-- drop messages not intended for AshenTwitch
	if module ~= "AshenTwitch" then return end
    if Commands[module] and Commands[module][command] then
	    Commands[module][command](source, args)
    end
end

Events.OnServerStarted.Add(initServer)
Events.OnClientCommand.Add(onClientCommand); -- Listening Events from Client side.
