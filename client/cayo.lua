-- Cayo Perico: the island itself and its radar / pause-map picture.
--
-- Picture: the game draws the island radar from stream/day/gfx/int3232302352.gfx,
-- a small loader that shows the texture lumo_cayo from stream/cayo/day/lumo_cayo.ytd.
-- At night that texture is pointed at stream/cayo/night/lumo_cayo_n.ytd, the same
-- way the mainland tiles switch. Edit the YTDs to change the artwork.
--
-- World: near the island its buildings, ground, roads and ambient audio load for
-- this client. Only what this script turned on is turned off again, so a match or
-- heist script that loads the island itself is never undone. The game's
-- island-only minimap mode is not used: it would hide the mainland on the map.
local world = Config.Cayo
local ISLAND = GetHashKey('h4_fake_islandx')
local ORIGIN = vec2(4700.0, -5145.0)    -- where the island's radar picture is anchored
local CENTRE = vec2(4900.0, -5250.0)
local RADAR_RANGE = 3000.0              -- how close before the island shows on the radar
local DAY, NIGHT, TEXTURE = 'lumo_cayo', 'lumo_cayo_n', 'lumo_cayo'
-- Opposite corners of the picture, so the pause map can scroll over the island.
local CORNERS = { { 3705.0, -4147.65 }, { 5696.0, -6142.65 } }

local blips = {}
local worldOn = false                   -- true only while WE have the island loaded
local nightOn = false
local stopping = false

local function setBlips(on)
    if on and #blips == 0 then
        for _, c in ipairs(CORNERS) do
            local blip = AddBlipForCoord(c[1], c[2], 0.0)
            SetBlipDisplay(blip, 4)
            SetBlipAlpha(blip, 0)
            blips[#blips + 1] = blip
        end
    elseif not on and #blips > 0 then
        for _, blip in ipairs(blips) do RemoveBlip(blip) end
        blips = {}
    end
end

-- Natives by hash: older SDKs lack the names.
local function islandNatives(on)
    Citizen.InvokeNative(0x9A9D1BA639675CF1, 'HeistIsland', on)        -- SET_ISLAND_ENABLED
    Citizen.InvokeNative(0xF74B1FFA4A15FBEA, on and 1 or 0)            -- SET_AI_GLOBAL_PATH_NODES_TYPE
    SetAudioFlag('PlayerOnDLCHeist4Island', on)
    SetAmbientZoneListStatePersistent('AZL_DLC_Hei4_Island_Zones', on, true)
    SetAmbientZoneListStatePersistent('AZL_DLC_Hei4_Island_Disabled_Zones', not on, true)
end

-- Someone who joins (or respawns) standing on the island would drop through the
-- not-yet-loaded ground; hold them in place until its collision is there.
local function holdForCollision(ped)
    if IsPedInAnyVehicle(ped, false) or IsEntityPositionFrozen(ped) then return end
    local c = GetEntityCoords(ped)
    FreezeEntityPosition(ped, true)
    local deadline = GetGameTimer() + 5000
    while not stopping and GetGameTimer() < deadline and not HasCollisionLoadedAroundEntity(ped) do
        RequestCollisionAtCoord(c.x, c.y, c.z)
        Wait(100)
    end
    FreezeEntityPosition(ped, false)
end

local function setWorld(on, ped, distance)
    if worldOn == on then return end
    worldOn = on
    islandNatives(on)
    if on and distance < world.land then holdForCollision(ped) end
end

local function setNight(on)
    if nightOn == on then return end
    RemoveReplaceTexture(DAY, TEXTURE)
    if on then AddReplaceTexture(DAY, TEXTURE, NIGHT, TEXTURE) end
    nightOn = on
end

--- Keeps the dictionaries resident and picks day or night. Returns whether the
--- day picture is loaded, so the island movie never starts without it.
local function updateTextures(show)
    if not show then
        setNight(false)
        return false
    end
    RequestStreamedTextureDict(DAY, false)
    local wantNight = Lumo.phase == 'night' and Lumo.packs.cayoNight
    if wantNight then RequestStreamedTextureDict(NIGHT, false) end
    local dayLoaded = HasStreamedTextureDictLoaded(DAY)
    -- A replacement only attaches to a picture that is resident (see main.lua),
    -- and is lost if the day dictionary reloads, so re-apply after that.
    if not dayLoaded then nightOn = nil end
    -- Stay on the day picture until both have finished downloading.
    setNight(wantNight and dayLoaded and HasStreamedTextureDictLoaded(NIGHT) or false)
    return dayLoaded
end

-- Forcing the island movie every frame would hide the radar map of whatever
-- real interior the player is in, so it only runs near the island or on the
-- pause map, and never inside an interior.
local function wantedOnRadar(ped, distance)
    if GetInteriorFromEntity(ped) ~= 0 then return false end
    return IsPauseMenuActive() or distance < RADAR_RANGE
end

local nextSlow, ready, distance = 0, false, math.huge

CreateThread(function()
    while not stopping do
        local s = Lumo.current()
        local ped = PlayerPedId()
        local show = s.cayo and Lumo.packs.cayo
        local now = GetGameTimer()
        if now >= nextSlow then
            nextSlow = now + 500
            distance = #(GetEntityCoords(ped).xy - CENTRE)
            setBlips(show)
            ready = updateTextures(show)
            -- Hysteresis so sailing along the edge does not load/unload repeatedly.
            local limit = worldOn and world.leave or world.enter
            setWorld(s.cayoWorld and distance < limit, ped, distance)
        end
        if show and ready and wantedOnRadar(ped, distance) then
            SetRadarAsExteriorThisFrame()
            SetRadarAsInteriorThisFrame(ISLAND, ORIGIN.x, ORIGIN.y, 0, 0)
            Wait(0)
        else
            Wait(500)
        end
    end
end)

function Lumo.cayoDebug()
    local distance = #(GetEntityCoords(PlayerPedId()).xy - CENTRE)
    print(('  Cayo world=%s distance=%.0fm picture=%s dayLoaded=%s nightLoaded=%s'):format(
        tostring(worldOn), distance, nightOn and 'night' or 'day',
        tostring(HasStreamedTextureDictLoaded(DAY)), tostring(HasStreamedTextureDictLoaded(NIGHT))))
end

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    stopping = true
    setBlips(false)
    setNight(false)
    if worldOn then worldOn = false; islandNatives(false) end
    SetStreamedTextureDictAsNoLongerNeeded(DAY)
    SetStreamedTextureDictAsNoLongerNeeded(NIGHT)
end)
