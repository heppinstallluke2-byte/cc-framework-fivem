SavedVehicles = {}
EnabledVehicles = {}
PlayerServerId = GetPlayerServerId(PlayerId())

local function getVehicleIdentity(entity)
	if not entity or entity == 0 or not DoesEntityExist(entity) then return nil end
	local model = GetEntityModel(entity)
	local plate = GetVehicleNumberPlateText(entity) or ""
	plate = tostring(plate):gsub("^%s+", ""):gsub("%s+$", "")
	return tostring(model) .. "|" .. plate, model, plate
end

local function clearExtraBoneCache(state)
	for _, extra in pairs(state.extras or {}) do
		extra.index = nil
	end
end

local function createVehicleState(netId)
	local state = {
		netId = netId,
		stage = 0,
		siren = { tone = 0, enabled = false },
		bullhorn = { enabled = false },
		pattern = {}
	}
	for _, name in ipairs({ "PRIMARY", "REARPRIMARY", "SECONDARY", "WARNING" }) do
		state.pattern[name] = { enabled = false, current = 1, updated = 0, stages = {} }
	end
	return state
end

RegisterNetEvent("ELS:ChangeStage")
AddEventHandler("ELS:ChangeStage", function(player, netId, generation, modelHash, plate, stage)
	if player == PlayerServerId or type(stage) ~= "number" or stage < 0 or stage > 2 then return end
	local state = GetSavedVehicleState(netId, generation, modelHash, plate)
	if not state then return end
	state.stage = stage
	if state.config then Controller.OnStageChange(state) end
end)

RegisterNetEvent("ELS:ToggleSiren")
AddEventHandler("ELS:ToggleSiren", function(player, netId, generation, modelHash, plate, tone)
	if player == PlayerServerId or type(tone) ~= "number" or tone < 0 then return end
	local state = GetSavedVehicleState(netId, generation, modelHash, plate)
	if not state then return end
	if state.config and tone > #(state.siren.sounds or {}) then return end
	state.siren.tone = tone
	state.siren.enabled = tone ~= 0
	if state.config then Controller.OnSirenChange(state) end
end)

RegisterNetEvent("ELS:ToggleBullhorn")
AddEventHandler("ELS:ToggleBullhorn", function(player, netId, generation, modelHash, plate, enabled)
	if player == PlayerServerId or type(enabled) ~= "boolean" then return end
	local state = GetSavedVehicleState(netId, generation, modelHash, plate)
	if not state then return end
	state.bullhorn.enabled = enabled
	if state.config then Controller.OnBullhornChange(state) end
end)

RegisterNetEvent("ELS:PatternChange")
AddEventHandler("ELS:PatternChange", function(player, netId, generation, modelHash, plate, pattern, enabled)
	if player == PlayerServerId or type(pattern) ~= "string" or type(enabled) ~= "boolean" then return end
	local state = GetSavedVehicleState(netId, generation, modelHash, plate)
	local patternState = state and state.pattern and state.pattern[pattern]
	if not patternState then return end
	patternState.enabled = enabled
	if state.config and not enabled then Controller.OnPatternDisable(state, pattern) end
end)

RegisterNetEvent("ELS:IndicatorChange")
AddEventHandler("ELS:IndicatorChange", function(netId, generation, modelHash, plate, mode, enabled)
	if type(mode) ~= "number" or mode < 1 or mode > 3 or type(enabled) ~= "boolean" then return end
	local state = GetSavedVehicleState(netId, generation, modelHash, plate)
	if not state or not state.entity or not state.config or not DoesEntityExist(state.entity) then return end
	if mode == 1 then
		SetVehicleIndicatorLights(state.entity, 0, false)
		SetVehicleIndicatorLights(state.entity, 1, enabled)
	elseif mode == 2 then
		SetVehicleIndicatorLights(state.entity, 0, enabled)
		SetVehicleIndicatorLights(state.entity, 1, false)
	else
		SetVehicleIndicatorLights(state.entity, 1, enabled)
		SetVehicleIndicatorLights(state.entity, 0, enabled)
	end
end)

RegisterNetEvent("ELS:VehicleRemoved")
AddEventHandler("ELS:VehicleRemoved", function(netId, generation)
	local state = SavedVehicles[netId]
	if state and type(generation) == "string" and state.generation == generation then
		VehicleLeftScope(netId, state)
		SavedVehicles[netId] = nil
		EnabledVehicles[netId] = nil
	end
end)

function GetSavedVehicleState(netId, expectedGeneration, expectedModel, expectedPlate)
	if type(netId) ~= "number" or netId < 1 then return nil end

	local entity = 0
	if NetworkDoesEntityExistWithNetworkId(netId) then
		entity = NetworkGetEntityFromNetworkId(netId)
		if not entity or entity == 0 or not DoesEntityExist(entity) then entity = 0 end
	end

	local state = SavedVehicles[netId]
	if expectedGeneration ~= nil then
		if type(expectedGeneration) ~= "string" then return nil end
		if state and state.generation and state.generation ~= expectedGeneration then
			VehicleLeftScope(netId, state)
			SavedVehicles[netId] = nil
			EnabledVehicles[netId] = nil
			state = nil
		end
		if not state then state = createVehicleState(netId); SavedVehicles[netId] = state end
		state.generation = expectedGeneration
		state.expectedModel = expectedModel
		state.expectedPlate = tostring(expectedPlate or ""):gsub("^%s+", ""):gsub("%s+$", "")
	end
	if entity ~= 0 then
		local identity, modelHash, plate = getVehicleIdentity(entity)
		local entityGeneration = Entity(entity).state.ccElsGeneration
		local staleIdentity = state and (
			(state.generation ~= nil and entityGeneration ~= nil and entityGeneration ~= state.generation)
			or (state.expectedModel ~= nil and modelHash ~= state.expectedModel)
			or (state.expectedPlate ~= nil and plate ~= state.expectedPlate)
		)
		if staleIdentity then
			VehicleLeftScope(netId, state)
			SavedVehicles[netId] = nil
			EnabledVehicles[netId] = nil
			return nil
		end
		if state and state.generation ~= nil and entityGeneration == nil then return nil end
		if VehicleConfigs and not VehicleConfigs[modelHash] then
			if state then VehicleLeftScope(netId, state) end
			SavedVehicles[netId] = nil
			EnabledVehicles[netId] = nil
			return nil
		end
		if state and state.identity and state.identity ~= identity then
			VehicleLeftScope(netId, state)
			SavedVehicles[netId] = nil
			EnabledVehicles[netId] = nil
			state = nil
		end
	end

	if not state then
		state = createVehicleState(netId)
		SavedVehicles[netId] = state
	end

	if entity ~= 0 then
		local identity, modelHash, plate = getVehicleIdentity(entity)
		if state.entity ~= entity then clearExtraBoneCache(state) end
		state.entity = entity
		state.identity = identity
		state.modelHash = modelHash
		state.plate = plate
		if not state.config and not LoadConfigurationIntoState(state) then
			VehicleLeftScope(netId, state)
			SavedVehicles[netId] = nil
			EnabledVehicles[netId] = nil
			return nil
		end
		local soundCount = #(state.siren.sounds or {})
		if state.siren.tone > soundCount then
			state.siren.tone = 0
			state.siren.enabled = false
		end
	end

	return state
end

function GetSavedVehicleStateUsingEntity(entity)
	if not entity or entity == 0 or not DoesEntityExist(entity) then return nil end
	local netId = NetworkGetNetworkIdFromEntity(entity)
	if not netId or netId < 1 then return nil end
	local state = GetSavedVehicleState(netId)
	if not state or state.entity ~= entity or not state.config then return nil end
	return state
end

function CheckVehicleStates()
	for netId, entity in pairs(EnabledVehicles) do
		local state = SavedVehicles[netId]
		local removeBinding = not entity or entity == 0 or not DoesEntityExist(entity)
		if not removeBinding and state and state.identity then
			removeBinding = getVehicleIdentity(entity) ~= state.identity
			if not removeBinding and state.generation ~= nil then
				removeBinding = Entity(entity).state.ccElsGeneration ~= state.generation
			end
		end
		if removeBinding then
			if state then VehicleLeftScope(netId, state) end
			EnabledVehicles[netId] = nil
			if state and state.identity and entity and entity ~= 0 and DoesEntityExist(entity) then
				SavedVehicles[netId] = nil
			end
		end
	end

	for netId, state in pairs(SavedVehicles) do
		if not EnabledVehicles[netId] and NetworkDoesEntityExistWithNetworkId(netId) then
			VehicleEnteredScope(netId, state)
		end
	end
end

function VehicleEnteredScope(netId, state)
	local entity = NetworkGetEntityFromNetworkId(netId)
	if not entity or entity == 0 or not DoesEntityExist(entity) then return end

	state = GetSavedVehicleState(netId)
	if not state or not state.config or state.entity ~= entity then return end
	EnabledVehicles[netId] = entity

	SetVehicleAutoRepairDisabled(entity, true)
	SetVehicleHasMutedSirens(entity, true)

	if state.stage ~= 0 then
		Controller.OnStageChange(state)
		if state.siren.tone ~= 0 then Controller.OnSirenChange(state) end
	end
	if state.bullhorn.enabled then Controller.OnBullhornChange(state) end
end

function VehicleLeftScope(netId, state)
	EnabledVehicles[netId] = nil
	if not state then return end

	if state.siren and state.siren.handle then
		StopSound(state.siren.handle)
		ReleaseSoundId(state.siren.handle)
		state.siren.handle = nil
	end
	if state.bullhorn and state.bullhorn.handle then
		StopSound(state.bullhorn.handle)
		ReleaseSoundId(state.bullhorn.handle)
		state.bullhorn.handle = nil
	end

	clearExtraBoneCache(state)
	state.entity = nil
end

AddEventHandler("onResourceStop", function(resourceName)
	if resourceName ~= GetCurrentResourceName() then return end

	for _, state in pairs(SavedVehicles) do
		if state then
			if state.siren and state.siren.handle then
				StopSound(state.siren.handle)
				ReleaseSoundId(state.siren.handle)
				state.siren.handle = nil
			end
			if state.bullhorn and state.bullhorn.handle then
				StopSound(state.bullhorn.handle)
				ReleaseSoundId(state.bullhorn.handle)
				state.bullhorn.handle = nil
			end
		end
	end
end)

function LoadConfigurationIntoState(state)
	local config = VehicleConfigs and VehicleConfigs[GetEntityModel(state.entity)]
	if not config then return false end

	state.bullhorn.configEnabled = config.sirens.bullHorn
	state.bullhorn.sound = config.sirens.bullHornSound

	state.siren.configEnabled = config.sirens.enabled
	state.siren.sounds = config.sirens.sounds

	local lightSetup = config.lightSetup or {}
	local patternType = lightSetup.lightPattern or "leds"
	
	local primary = Config.Pattern["PRIMARY"][patternType]
	if not primary then primary = Config.Pattern["PRIMARY"]["leds"] end
	state.pattern["PRIMARY"].stages = primary

	local isLuke = lightSetup.useDifferentOnScene == true

	if isLuke then
		state.pattern["REARPRIMARY"].stages = Config.Pattern["LUKE"]
	else
		local rearPrimary = Config.Pattern["REARPRIMARY"][patternType]
		if not rearPrimary then rearPrimary = Config.Pattern["REARPRIMARY"]["leds"] end
		state.pattern["REARPRIMARY"].stages = rearPrimary
	end

	local secondary = Config.Pattern["SECONDARY"][patternType]
	if not secondary then secondary = Config.Pattern["SECONDARY"]["leds"] end
	state.pattern["SECONDARY"].stages = secondary

	local warning = Config.Pattern["WARNING"][patternType]
	if not warning then warning = Config.Pattern["WARNING"]["leds"] end
	state.pattern["WARNING"].stages = warning

	state.extras = {}

	for k, v in pairs(config.extras or {}) do
		local extra = {}
		extra.enabled = v.enabled
		extra.lighting = v.allowEnvLight
		extra.colour = v.colour

		if not v.offSetX or not v.offSetY or not v.offSetZ then
			extra.offset = vector3(0.0, 0.0, 0.0)
		else
			extra.offset = vector3(tonumber(v.offSetX), tonumber(v.offSetY), tonumber(v.offSetZ))
		end
		
		extra.rotations = {}
		
		local id = tonumber(string.sub(k, 6))
		state.extras[id] = extra
	end

	for k, v in pairs(config.extraRotations or {}) do
		local id = tonumber(string.sub(k, 6))
		local extra = state.extras[id]

		for i, v in ipairs(v) do
			if not extra then break end
			--[[if isLuke then
				extra.rotations[#extra.rotations + 1] = vector3(tonumber(v.rotateX), -(tonumber(v.rotateY)), tonumber(v.rotateZ))
			else]]
				extra.rotations[#extra.rotations + 1] = vector3(tonumber(v.rotateX), tonumber(v.rotateY), tonumber(v.rotateZ))
			--[[end]]
		end
	end

	state.config = {}
	state.config.name = config.name
	state.config.secondaryWithPrimary = lightSetup.secondaryWithPrimary == true or lightSetup.seconaryWithPrimary == true
	state.config.warningWithPrimary = lightSetup.warningWithPrimary == true
	return true
end
