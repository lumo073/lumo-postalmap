-- Pause-map zoom levels, radar zoom and the square/circle shape.
-- Zoom and shape stay untouched while a HUD from Config.HudResources runs.

-- Zoom levels match the tile layout; changing them moves or scales the map.
-- Steps 2-4 spread evenly up to Config.MaxMapZoom, where the tiles stay sharp.
CreateThread(function()
    local max = math.max(Config.MaxMapZoom or 12.0, 3.0)
    SetMapZoomDataLevel(0, 2.75, 0.9, 0.08, 0.0, 0.0)
    SetMapZoomDataLevel(1, 2.8, 0.9, 0.08, 0.0, 0.0)
    SetMapZoomDataLevel(2, 2.8 + (max - 2.8) / 3, 0.9, 0.08, 0.0, 0.0)
    SetMapZoomDataLevel(3, 2.8 + (max - 2.8) * 2 / 3, 0.9, 0.08, 0.0, 0.0)
    SetMapZoomDataLevel(4, max, 0.9, 0.08, 0.0, 0.0)
    SetMapZoomDataLevel(5, 55.0, 0.0, 0.1, 2.0, 1.0)   -- golf course
    SetMapZoomDataLevel(6, 450.0, 0.0, 0.1, 1.0, 1.0)  -- interior
    SetMapZoomDataLevel(7, 4.5, 0.0, 0.0, 0.0, 0.0)    -- gallery
    SetMapZoomDataLevel(8, 11.0, 0.0, 0.0, 2.0, 3.0)   -- gallery maximised
end)

local hudName, hudCheckedAt = nil, nil

--- Name of the running HUD that owns zoom and shape, or nil (re-checked every 2 s).
function Lumo.hud()
    local now = GetGameTimer()
    if hudCheckedAt and now - hudCheckedAt < 2000 then return hudName end
    hudCheckedAt, hudName = now, nil
    for _, name in ipairs(Config.HudResources) do
        if GetResourceState(name) == 'started' then hudName = name; break end
    end
    return hudName
end

-- Radar zoom ---------------------------------------------------------------------

-- The game drifts the radar zoom back on some transitions, so it is re-applied.
CreateThread(function()
    while true do
        local zoom = Config.Radar.zoom or 0
        if zoom <= 0 then return end   -- nothing to hold
        if not Lumo.hud() then SetRadarZoom(zoom) end
        Wait(2000)
    end
end)

-- Shape --------------------------------------------------------------------------

-- Component rects calibrated for the bundled masks (bottom-left radar).
local LAYOUTS = {
    square = {
        minimap = { 0.0, -0.030, 0.1638, 0.183 },
        minimap_mask = { 0.0, 0.017, 0.128, 0.20 },
        minimap_blur = { -0.01, 0.042, 0.262, 0.300 },
    },
    circle = {
        minimap = { -0.0100, 0.025, 0.180, 0.258 },
        minimap_mask = { 0.200, 0.058, 0.065, 0.20 },
        minimap_blur = { -0.002, 0.043, 0.252, 0.338 },
    },
}
local MASKS = { square = 'lumo_squaremask', circle = 'lumo_circlemask' }

local shaped = false

local function applyShape(shape)
    if shape == 'hud' or Lumo.hud() then
        if shaped then
            RemoveReplaceTexture('platform:/textures/graphics', 'radarmasksm')
            SetMinimapClipType(0)
            shaped = false
        end
        return
    end

    local dict = MASKS[shape]
    RequestStreamedTextureDict(dict, false)
    local deadline = GetGameTimer() + 2000
    while not HasStreamedTextureDictLoaded(dict) and GetGameTimer() < deadline do Wait(10) end

    -- Wide screens: pull the radar back into the corner.
    local sw, sh = GetActiveScreenResolution()
    local aspect = sw / sh
    local shift = aspect > 16 / 9 and ((16 / 9 - aspect) / 3.6) - 0.008 or 0.0

    SetMinimapClipType(shape == 'circle' and 1 or 0)
    if HasStreamedTextureDictLoaded(dict) then
        AddReplaceTexture('platform:/textures/graphics', 'radarmasksm', dict, 'radarmasksm')
    end
    for component, r in pairs(LAYOUTS[shape]) do
        SetMinimapComponentPosition(component, 'L', 'B', r[1] + shift, r[2], r[3], r[4])
    end
    -- Expanding and collapsing the big map makes the radar pick up the change.
    SetBigmapActive(true, false)
    Wait(50)
    SetBigmapActive(false, false)
    shaped = true
end

CreateThread(function() applyShape(Config.Radar.shape or 'hud') end)

AddEventHandler('onResourceStop', function(resource)
    if resource == GetCurrentResourceName() and shaped then
        RemoveReplaceTexture('platform:/textures/graphics', 'radarmasksm')
    end
end)
