-- lumo-postalmap: picks the tile set (postal / street names, day / night) and
-- redirects the game's minimap tiles to it. Game natives only, so it runs on
-- any framework or none.

Lumo = {
    TAG = '[lumo-postalmap]',
    settings = Settings.sanitize(Config.Defaults),
    packs = {},
    phase = 'day',      -- 'day' or 'night', what is showing right now
    draft = nil,        -- unsaved settings previewed in the panel
    preview = nil,      -- 'day' / 'night' forced from the panel
    personal = nil,     -- 'day' / 'night' forced with /minimap
}

local listeners = {}

--- fn(settings) runs whenever the effective settings change.
function Lumo.onChange(fn)
    listeners[#listeners + 1] = fn
end

--- The settings in effect for this player: the panel draft while an admin is
--- previewing, otherwise what the server published.
function Lumo.current()
    return Lumo.draft or Lumo.settings
end

function Lumo.notify(text)
    BeginTextCommandThefeedPost('STRING')
    AddTextComponentSubstringPlayerName(text)
    EndTextCommandThefeedPostTicker(false, false)
end

RegisterNetEvent('lumo-postalmap:notify', Lumo.notify)

-- Tile sets ----------------------------------------------------------------------

-- minimap_R_C.ytd and minimap_sea_R_C.ytd hold the same texture,
-- minimap_sea_R_C, so both dictionaries are pointed at one replacement.
local TILES = { '0_0', '0_1', '1_0', '1_1', '2_0', '2_1' }
local SLOW_DOWNLOAD = 60     -- seconds before a debug note about a slow tile download

local active = { prefix = false, lod = false }   -- false = stock day tiles
local dirty = true
local bound, boundLod = {}, false

local function nightAtHour(s, hour)
    if s.dayStart == s.nightStart then return false end
    if s.nightStart > s.dayStart then
        return hour >= s.nightStart or hour < s.dayStart
    end
    return hour >= s.nightStart and hour < s.dayStart   -- night starts after midnight
end

local function wantedPhase()
    local s = Lumo.current()
    if Lumo.preview then return Lumo.preview end
    if Lumo.personal and s.playerToggle then return Lumo.personal end
    if s.cycle ~= 'auto' then return s.cycle end
    return nightAtHour(s, GetClockHours()) and 'night' or 'day'
end

--- Dictionary prefix for a phase, or false for the stock (day standard) tiles.
--- A map whose files are missing falls back to the standard map.
local function prefixFor(phase)
    local p = Lumo.packs
    local map = Settings.Maps[Lumo.current().map] or Settings.Maps.standard
    if map.pack and not p[map.pack] then map = Settings.Maps.standard end
    if phase == 'day' then return map.day end
    if p[map.night.pack] then return map.night.prefix end
    if p.night then return 'nm_' end
    return false
end

local function dictsOf(set)
    local list = {}
    if set.prefix then
        for _, rc in ipairs(TILES) do list[#list + 1] = set.prefix .. 'minimap_' .. rc end
    end
    if set.lod then list[#list + 1] = 'nm_minimap_lod_128' end
    return list
end

local function sameSet(a, b)
    return a and b and a.prefix == b.prefix and a.lod == b.lod
end

local function request(list)
    for _, txd in ipairs(list) do RequestStreamedTextureDict(txd, false) end
end

local function allLoaded(list)
    for _, txd in ipairs(list) do
        if not HasStreamedTextureDictLoaded(txd) then return false end
    end
    return true
end

-- FiveM attaches a replacement to the stock texture object resident at that
-- moment, and does not re-attach it when the game loads that dictionary again.
-- The pause map loads its tiles only when opened and the radar reloads its own
-- while a player joins, so either came up as the stock map. The stock
-- dictionaries are therefore held resident while redirected, and a tile is only
-- bound once they are.
local LOD = 'minimap_lod_128'
local held = {}   -- stock dictionaries this script holds resident, by tile ('lod' for LOD)

local function stockDicts(rc)
    return { 'minimap_' .. rc, 'minimap_sea_' .. rc }
end

--- Returns whether the tile now shows `prefix` (false while its stock
--- dictionaries are still loading).
local function redirectTile(rc, prefix)
    if bound[rc] == prefix then return true end
    local tex = 'minimap_sea_' .. rc
    local stock = stockDicts(rc)
    if prefix then
        request(stock)
        held[rc] = true
        if not allLoaded(stock) then return false end
    end
    for _, txd in ipairs(stock) do
        RemoveReplaceTexture(txd, tex)
        if prefix then AddReplaceTexture(txd, tex, prefix .. 'minimap_' .. rc, tex) end
    end
    -- Only drop a hold this script took: the game keeps its own on these.
    if not prefix and held[rc] then
        for _, txd in ipairs(stock) do SetStreamedTextureDictAsNoLongerNeeded(txd) end
        held[rc] = nil
    end
    bound[rc] = prefix
    return true
end

local function redirectLod(on)
    if boundLod == on then return end
    if on then
        RequestStreamedTextureDict(LOD, false)
        held.lod = true
        if not HasStreamedTextureDictLoaded(LOD) then return end
    end
    RemoveReplaceTexture(LOD, LOD)
    if on then
        AddReplaceTexture(LOD, LOD, 'nm_minimap_lod_128', LOD)
    elseif held.lod then
        SetStreamedTextureDictAsNoLongerNeeded(LOD)
        held.lod = nil
    end
    boundLod = on
end

local function redirect(set)
    for _, rc in ipairs(TILES) do redirectTile(rc, set.prefix) end
    redirectLod(set.lod)
end

-- Forget what is bound so the next update applies every redirection afresh.
-- Used where the game may have swapped the stock textures underneath us
-- (joining, spawning, opening the pause map).
local function rebindAll()
    bound, boundLod = {}, nil
    dirty = true
end

--- A stock dictionary that stopped being resident (the session reset while
--- joining) comes back as new textures without the redirection. Cheap enough
--- to run on every tick of the update loop.
local function dropUnloaded()
    for rc, prefix in pairs(bound) do
        if prefix and not allLoaded(stockDicts(rc)) then bound[rc] = nil; dirty = true end
    end
    if boundLod and not HasStreamedTextureDictLoaded(LOD) then boundLod = nil; dirty = true end
end

local function rebindSoon()
    CreateThread(function()
        for _, delay in ipairs({ 2000, 10000 }) do
            Wait(delay)
            rebindAll()
        end
    end)
end

--- Drop our request for every dictionary in `list` that no set in `keep` uses.
local function release(list, ...)
    local keep = {}
    for _, set in ipairs({ ... }) do
        for _, txd in ipairs(dictsOf(set)) do keep[txd] = true end
    end
    -- A partially streamed set can still use tiles from the previous set.
    for rc, prefix in pairs(bound) do
        if prefix then keep[prefix .. 'minimap_' .. rc] = true end
    end
    if boundLod then keep.nm_minimap_lod_128 = true end
    for _, txd in ipairs(list) do
        if not keep[txd] then SetStreamedTextureDictAsNoLongerNeeded(txd) end
    end
end

-- Bind each tile as it becomes resident. One late tile (or the optional tiny
-- overview LOD) must not prevent every downloaded tile from appearing.
local pending, pendingSince, warned = nil, 0, false

local function update()
    local phase = wantedPhase()
    local set = { prefix = prefixFor(phase), lod = phase == 'night' and Lumo.packs.night or false }

    if set.lod then
        RequestStreamedTextureDict('nm_minimap_lod_128', false)
        if HasStreamedTextureDictLoaded('nm_minimap_lod_128') then redirectLod(true) end
    else
        redirectLod(false)
    end

    local fullyBound = true
    for _, rc in ipairs(TILES) do
        if bound[rc] ~= set.prefix then fullyBound = false; break end
    end
    if sameSet(set, active) and fullyBound then
        if pending then release(dictsOf(pending), active) end
        pending = nil
        Lumo.phase = phase
        return true
    end

    local need = dictsOf({ prefix = set.prefix, lod = false })
    if not sameSet(set, pending) then
        if pending then release(dictsOf(pending), active, set) end
        pending, pendingSince, warned = set, GetGameTimer(), false
    end
    request(need)   -- cheap when already requested, and retries a failed download

    local previous, ready = {}, 0
    for _, rc in ipairs(TILES) do
        if not set.prefix or HasStreamedTextureDictLoaded(set.prefix .. 'minimap_' .. rc) then
            local old = bound[rc]
            if redirectTile(rc, set.prefix) then
                ready = ready + 1
                if old and old ~= set.prefix then previous[#previous + 1] = old .. 'minimap_' .. rc end
            end
        end
    end
    release(previous, set)
    if ready > 0 then Lumo.phase = phase end

    if ready < #TILES then
        if not warned and GetGameTimer() - pendingSince > SLOW_DOWNLOAD * 1000 then
            warned = true
            local missing = {}
            for _, rc in ipairs(TILES) do
                if bound[rc] ~= set.prefix then
                    for _, txd in ipairs({ set.prefix .. 'minimap_' .. rc, table.unpack(stockDicts(rc)) }) do
                        if not HasStreamedTextureDictLoaded(txd) then missing[#missing + 1] = txd end
                    end
                end
            end
            Settings.log(('%d/6 tiles shown after %ds; waiting for %s')
                :format(ready, SLOW_DOWNLOAD, table.concat(missing, ', ')))
        end
        return false
    end

    release(dictsOf(active), set)
    active, pending = set, nil
    Lumo.phase = phase
    return true
end

--- What is being downloaded right now ('lsd_', 'nm_'...), or nil.
function Lumo.loading()
    return pending and (pending.prefix or 'day') or nil
end

--- Re-evaluate the tile set on the next tick instead of waiting for the clock.
function Lumo.refresh()
    dirty = true
end

CreateThread(function()
    local nextCheck, paused = 0, false
    while true do
        local now = GetGameTimer()
        -- Opening the pause map loads its tile dictionaries; bind them on open.
        local pause = IsPauseMenuActive()
        if pause and not paused then rebindAll() end
        paused = pause
        dropUnloaded()
        if dirty or pending or now >= nextCheck then
            dirty = false
            update()
            nextCheck = now + Config.ClockCheckSeconds * 1000
        end
        Wait(250)
    end
end)

-- Settings from the server ------------------------------------------------------

local function changed()
    Lumo.refresh()
    local s = Lumo.current()
    for _, fn in ipairs(listeners) do fn(s) end
end

local function receive(state)
    if type(state) ~= 'table' then return end
    Lumo.settings = Settings.sanitize(state.settings)
    Lumo.packs = state.packs or {}
    changed()
end

AddStateBagChangeHandler(Settings.StateKey, 'global', function(_, _, value)
    receive(value)
    TriggerEvent('lumo-postalmap:settingsUpdated')
end)

RegisterNetEvent('lumo-postalmap:settings', function(value)
    receive(value)
    TriggerEvent('lumo-postalmap:settingsUpdated')
end)

-- Read what is already published, and also ask the server directly: after a
-- server or resource restart the state bag can arrive after this script starts.
CreateThread(function()
    receive(GlobalState[Settings.StateKey])
    TriggerServerEvent('lumo-postalmap:requestSettings')
end)

--- Preview unsaved settings (nil to stop previewing).
function Lumo.setDraft(draft)
    Lumo.draft = draft and Settings.sanitize(draft, Lumo.settings) or nil
    changed()
end

function Lumo.setPreview(phase)
    Lumo.preview = (phase == 'day' or phase == 'night') and phase or nil
    Lumo.refresh()
end

-- Put the stock map back on stop, or the tiles would stay bound to
-- dictionaries this resource no longer streams.
AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    local resident = {}
    for rc, prefix in pairs(bound) do
        if prefix then resident[#resident + 1] = prefix .. 'minimap_' .. rc end
    end
    bound, boundLod = {}, nil
    redirect({ prefix = false, lod = false })
    for rc in pairs(held) do
        if rc == 'lod' then SetStreamedTextureDictAsNoLongerNeeded(LOD) else release(stockDicts(rc)) end
    end
    release(resident)
    release(dictsOf(active))
    if pending then release(dictsOf(pending)) end
end)

-- Player commands ----------------------------------------------------------------

RegisterCommand(Config.PlayerCommand, function(_, args)
    if not Lumo.current().playerToggle then
        Lumo.notify('Changing the map is turned off on this server.')
        return
    end
    local arg = (args[1] or ''):lower()
    if arg == 'day' or arg == 'off' then
        Lumo.personal = 'day'
    elseif arg == 'night' or arg == 'on' then
        Lumo.personal = 'night'
    elseif arg == 'auto' then
        Lumo.personal = nil
    else
        Lumo.notify(('Use /%s day, night or auto'):format(Config.PlayerCommand))
        return
    end
    Lumo.refresh()
    Lumo.notify(Lumo.personal and ('Map locked to ' .. Lumo.personal) or 'Map follows the server again')
end, false)

TriggerEvent('chat:addSuggestion', '/' .. Config.PlayerCommand, 'Day or night map, just for you', {
    { name = 'mode', help = 'day, night or auto' },
})

-- Shows what is active and whether each set streams; check this first if the
-- map never changes.
RegisterCommand('minimapdebug', function()
    local s = Lumo.current()
    print(('%s hour=%d phase=%s map=%s cycle=%s preview=%s personal=%s'):format(
        Lumo.TAG, GetClockHours(), Lumo.phase, s.map, s.cycle,
        tostring(Lumo.preview), tostring(Lumo.personal)))
    print(('  active prefix=%s lod=%s, downloading=%s'):format(
        tostring(active.prefix), tostring(active.lod), tostring(Lumo.loading())))
    for name, ok in pairs(Lumo.packs) do print(('  pack %-13s installed=%s'):format(name, tostring(ok))) end
    if Lumo.cayoDebug then Lumo.cayoDebug() end
    if Lumo.radarDebug then Lumo.radarDebug() end
    -- Inspect only: debug must not start downloading three unused map sets.
    for _, txd in ipairs(dictsOf(pending or active)) do
        print(('  %-20s loaded=%s'):format(txd, tostring(HasStreamedTextureDictLoaded(txd))))
    end
end, false)

-- Re-apply tile redirections once the player is in the world (see rebindAll).
CreateThread(function()
    while GetIsLoadingScreenActive() or not NetworkIsPlayerActive(PlayerId()) do Wait(500) end
    rebindSoon()
end)

AddEventHandler('playerSpawned', rebindSoon)
-- Framework character-loaded events come from the server.
for _, event in ipairs({ 'QBCore:Client:OnPlayerLoaded', 'qbx_core:client:playerLoaded', 'esx:playerLoaded' }) do
    RegisterNetEvent(event, rebindSoon)
end
