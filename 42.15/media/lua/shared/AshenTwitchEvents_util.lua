function GetZombieDistance(zombie, player)
	local zx = zombie:getX()
	local zy = zombie:getY()
	local px = player:getX()
	local py = player:getY()
	local dist = math.sqrt((zx - px) ^ 2 + (zy - py) ^ 2)
	return dist
end

AshenTwitchEvents = AshenTwitchEvents or {}

local function isGoodSpawnSquare(sq)
	return sq ~= nil and sq:isSolidFloor() and sq:isFree(false)
end

-- Finds a free square with a solid floor at x,y,z or, if that one is not
-- usable (water, wall, outside the map, not loaded), in rings around it.
-- Returns square, distance moved (nil if nothing found within maxSearch).
function AshenTwitchEvents.findSpawnSquare(x, y, z, maxSearch)
	local cell = getCell()
	x, y, z = math.floor(x), math.floor(y), math.floor(z or 0)
	local sq = cell:getGridSquare(x, y, z)
	if isGoodSpawnSquare(sq) then return sq, 0 end
	for r = 1, maxSearch or 8 do
		for dx = -r, r do
			for dy = -r, r do
				if math.abs(dx) == r or math.abs(dy) == r then
					sq = cell:getGridSquare(x + dx, y + dy, z)
					if isGoodSpawnSquare(sq) then return sq, r end
				end
			end
		end
	end
	return nil
end

-- Spawns `count` zombies at x,y,z and sends them towards `target`.
-- Must run where zombies are authoritative: the server in MP, the game in SP.
-- opts.runner    -> sprinter
-- opts.toothless -> no teeth
-- opts.attract   -> radius of the noise made at the target (default 35, 0 = none)
-- Returns a Lua table of { zombie = IsoZombie, id = onlineID }.
function AshenTwitchEvents.spawnTwitchZombies(x, y, z, count, opts, target)
	opts = opts or {}
	local spawned = {}
	-- vanilla /createhorde2 refuses invalid squares: do the same, but look around first
	local sq, moved = AshenTwitchEvents.findSpawnSquare(x, y, z, 8)
	if not sq then
		print("AshenTwitch spawn: no usable square near " .. math.floor(x) .. "," .. math.floor(y) .. "," .. math.floor(z or 0))
		return spawned
	end
	if moved > 0 then
		print("AshenTwitch spawn: moved " .. moved .. " tiles to a usable square")
	end
	-- same call used by the vanilla /createhorde2 server command
	local list = addZombiesInOutfit(sq:getX(), sq:getY(), sq:getZ(), count, nil, nil)
	if not list then return spawned end

	local staleOwners = {}
	for i = 0, list:size() - 1 do
		local zombie = list:get(i)
		if isServer() then
			-- Zombie objects are pooled: a reused one can keep the owner (client) of its
			-- previous life. The server then thinks it is already owned and never hands it
			-- to a client, so nobody sees it. Clear it: NetworkZombieManager.updateAuth
			-- assigns the right owner on the next server update.
			local owner = zombie:getOwnerPlayer()
			if zombie:getOwner() ~= nil or owner ~= nil then
				table.insert(staleOwners, tostring(zombie:getOnlineID()) .. "=" .. (owner and owner:getUsername() or "conn"))
				zombie:setOwner(nil)
				zombie:setOwnerPlayer(nil)
			end
		end
		if opts.runner then
			-- B42: setWalkType alone only stores the string; doSprinter sets the real speed.
			-- The walk type is what MP sync sends (clients run setSpeedTypeFromWalkType on it).
			zombie:setWalkType("sprint1")
			zombie:doSprinter()
		end
		if opts.toothless then
			zombie:setNoTeeth(true)
		end
		if target then
			zombie:setTarget(target)
			zombie:pathToCharacter(target)
		end
		zombie:getModData().ashenTwitch = true
		table.insert(spawned, { zombie = zombie, id = zombie:getOnlineID() })
	end

	if #staleOwners > 0 then
		print("AshenTwitch spawn: cleared stale owner on " .. table.concat(staleOwners, " "))
	end

	local attract = opts.attract or 35
	if target and attract > 0 and #spawned > 0 then
		addSound(target, math.floor(target:getX()), math.floor(target:getY()), math.floor(target:getZ()), attract, attract)
	end
	return spawned
end

-- Removes a zombie spawned by spawnTwitchZombies, if it is still the same one
-- (zombie objects are pooled and can be reused after death).
function AshenTwitchEvents.despawnTwitchZombie(entry)
	local zombie = entry.zombie
	if not zombie or zombie:isDead() then return false end
	if not zombie:getModData().ashenTwitch or zombie:getOnlineID() ~= entry.id then return false end
	zombie:removeFromWorld()
	zombie:removeFromSquare()
	return true
end