-- Owns the map settings: loads them from the server's KVP store, lets admins
-- change them from the panel, and publishes them to every client through
-- GlobalState (and directly to any client that asks).

local RES = GetCurrentResourceName()
local KVP = 'settings'
-- A copy next to the resource, for servers whose KVP database gets wiped with
-- the cache folder. Not in git (.gitignore), so pulls never overwrite it.
local FILE = 'saved-settings.json'
local LEGACY_FILE = 'data/settings.json'   -- where 1.0.1 builds before KVP saved them
local TAG = '[lumo-postalmap]'
local log = Settings.log

local packs = {}
for name, path in pairs(Settings.Packs) do
    -- Server-side LoadResourceFile reads straight from disk, so this is a plain
    -- "is the file there" check, done once at start.
    packs[name] = LoadResourceFile(RES, path) ~= nil
end

local settings

local function fitToPacks(s)
    local map = Settings.Maps[s.map]
    if map and map.pack and not packs[map.pack] then s.map = 'standard' end
    return s
end

local function state()
    return { settings = settings, packs = packs }
end

local function publish()
    GlobalState[Settings.StateKey] = state()
    TriggerClientEvent('lumo-postalmap:settings', -1, state())
end

local function save()
    local raw = json.encode(settings)
    SetResourceKvp(KVP, raw)
    SaveResourceFile(RES, FILE, raw, -1)
end

local function decode(raw)
    local ok, value = pcall(json.decode, raw or '')
    return ok and type(value) == 'table' and value or nil
end

do
    local saved, from = decode(GetResourceKvpString(KVP)), 'kvp'
    if not saved then saved, from = decode(LoadResourceFile(RES, FILE)), FILE end
    if not saved then saved, from = decode(LoadResourceFile(RES, LEGACY_FILE)), LEGACY_FILE end
    settings = fitToPacks(Settings.sanitize(saved))
    publish()
    log(saved and ('loaded saved settings from ' .. from) or 'no saved settings, using Config.Defaults')
    for name, ok in pairs(packs) do
        if not ok then log('optional pack not installed: ' .. name) end
    end
end

-- Clients ask on start, so they never depend on the state bag arriving first.
RegisterNetEvent('lumo-postalmap:requestSettings', function()
    TriggerClientEvent('lumo-postalmap:settings', source, state())
end)

-- Admins ---------------------------------------------------------------------------

local A = Config.Admin

local function started(name)
    return GetResourceState(name) == 'started'
end

-- Framework ranks. Each check is wrapped in pcall so a framework that changed
-- its API only skips that check instead of breaking the command.
local frameworks = {
    {
        -- qbx_core ships a qb-core bridge, so this covers Qbox too.
        name = 'qb-core',
        active = function() return started('qb-core') or started('qbx_core') end,
        check = function(src)
            local QBCore = exports['qb-core']:GetCoreObject()
            for _, perm in ipairs(A.qbcore) do
                if QBCore.Functions.HasPermission(src, perm) then return perm end
            end
        end,
    },
    {
        name = 'es_extended',
        active = function() return started('es_extended') end,
        check = function(src)
            local ok, ESX = pcall(function() return exports['es_extended']:getSharedObject() end)
            if not ok or not ESX then   -- ESX before Legacy has no export, only the event
                TriggerEvent('esx:getSharedObject', function(obj) ESX = obj end)
            end
            local xPlayer = ESX and ESX.GetPlayerFromId(src)
            local group = xPlayer and xPlayer.getGroup()
            for _, allowed in ipairs(A.esx) do
                if group == allowed then return group end
            end
        end,
    },
}

--- Why `src` is an admin ("ace lumo.postalmap.admin", "qb-core god"...), or nil.
local function adminReason(src)
    for _, id in ipairs(A.identifiers) do
        for _, own in ipairs(GetPlayerIdentifiers(src)) do
            if own == id then return 'identifier ' .. id end
        end
    end
    if A.ace and IsPlayerAceAllowed(src, A.ace) then return 'ace ' .. A.ace end
    if A.commandAce and IsPlayerAceAllowed(src, 'command') then return 'ace command' end
    if A.framework then
        for _, fw in ipairs(frameworks) do
            if fw.active() then
                local ok, rank = pcall(fw.check, src)
                if ok and rank then return fw.name .. ' ' .. rank end
                if not ok then print(('%s %s admin check failed: %s'):format(TAG, fw.name, rank)) end
            end
        end
    end
end

local function isAdmin(src)
    return adminReason(src) ~= nil
end

RegisterCommand(Config.SettingsCommand, function(src, args)
    if src == 0 then
        -- Console: `mapsettings` prints the settings, `mapsettings <id>` explains
        -- whether that player counts as an admin and why.
        local target = tonumber(args[1])
        if target then
            if not GetPlayerName(target) then
                print(('%s no player with id %d'):format(TAG, target))
            else
                local why = adminReason(target)
                print(('%s %s (%d): %s'):format(TAG, GetPlayerName(target), target,
                    why and ('admin via ' .. why) or 'NOT an admin'))
            end
            return
        end
        print(('%s current settings:\n%s'):format(TAG, json.encode(settings, { indent = true })))
        return
    end
    local why = adminReason(src)
    if not why then
        TriggerClientEvent('lumo-postalmap:notify', src, 'You are not allowed to change the map settings.')
        return
    end
    log(('%s opened the settings (admin via %s)'):format(GetPlayerName(src) or src, why))
    TriggerClientEvent('lumo-postalmap:openSettings', src)
end, false)

local function change(src, newSettings, what)
    if not isAdmin(src) then return end
    settings = fitToPacks(Settings.sanitize(newSettings, settings))
    save()
    publish()
    print(('%s %s %s the map settings'):format(TAG, GetPlayerName(src) or src, what))
end

RegisterNetEvent('lumo-postalmap:saveSettings', function(newSettings)
    change(source, newSettings, 'saved')
end)

RegisterNetEvent('lumo-postalmap:resetSettings', function()
    change(source, Config.Defaults, 'reset')
end)
