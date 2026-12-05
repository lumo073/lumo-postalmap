-- Settings panel. The server decides who may open it and re-checks on save;
-- while it is open the admin previews their changes locally.

local open = false

local function info()
    local s = Lumo.current()
    return {
        version = GetResourceMetadata(GetCurrentResourceName(), 'version', 0),
        gameBuild = GetGameBuildNumber(),
        mapBuild = 3889,
        hour = GetClockHours(),
        minute = GetClockMinutes(),
        phase = Lumo.phase,
        map = s.map,
        hud = Lumo.hud(),
        preview = Lumo.preview,
        loading = Lumo.loading(),
    }
end

local function close()
    if not open then return end
    open = false
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'close' })
    Lumo.setPreview(nil)
    Lumo.setDraft(nil)
end

RegisterNetEvent('lumo-postalmap:openSettings', function()
    open = true
    SetNuiFocus(true, true)
    SendNUIMessage({
        action = 'open',
        settings = Lumo.settings,
        defaults = Config.Defaults,
        packs = Lumo.packs,
        commands = { settings = Config.SettingsCommand, player = Config.PlayerCommand },
        info = info(),
    })
    -- Keep the status line live while the panel is open.
    CreateThread(function()
        while open do
            Wait(1000)
            if open then SendNUIMessage({ action = 'info', info = info() }) end
        end
    end)
end)

AddEventHandler('lumo-postalmap:settingsUpdated', function()
    if open then SendNUIMessage({ action = 'saved', settings = Lumo.settings, packs = Lumo.packs }) end
end)

RegisterNUICallback('draft', function(data, cb)
    if open then Lumo.setDraft(data.settings) end
    cb({ info = info() })
end)

RegisterNUICallback('preview', function(data, cb)
    if open then Lumo.setPreview(data.phase) end
    cb({ info = info() })
end)

RegisterNUICallback('save', function(data, cb)
    if open then TriggerServerEvent('lumo-postalmap:saveSettings', data.settings) end
    cb({ ok = true })
end)

RegisterNUICallback('reset', function(_, cb)
    if open then TriggerServerEvent('lumo-postalmap:resetSettings') end
    cb({ ok = true })
end)

RegisterNUICallback('close', function(_, cb)
    close()
    cb({ ok = true })
end)

AddEventHandler('onResourceStop', function(resource)
    if resource == GetCurrentResourceName() and open then SetNuiFocus(false, false) end
end)

TriggerEvent('chat:addSuggestion', '/' .. Config.SettingsCommand, 'Open the map settings (admin)')
