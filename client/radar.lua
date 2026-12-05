-- Radar look under lumo-ui (or this resource's own circle shape).
--
-- Solid radar: GTA draws the radar translucent, so the game world shows through
-- it even where the map tiles are fully opaque. A disc (round radar) or a
-- rectangle (square radar) in the map's own colour is drawn underneath it
-- ("before HUD" draw order), so the radar reads as solid.
--
-- Round clip: map tiles follow the round radar natively, but interior maps
-- (Cayo Perico, MLO radars) are clipped by the radar's square mask clip inside
-- the minimap movie. Our minimap.gfx gives that clip an ellipse, switched on with
-- LUMO_SET_ROUND while the radar is round. The pause map and the expanded radar
-- use other mask clips, so they always stay square.

local DICT, TEXTURE = 'lumo_radarbg', 'radarmasksm'
local BEFORE_HUD = 1        -- eGfxDrawOrder: GFX_ORDER_BEFORE_HUD
local AFTER_HUD = 4         -- the default for script drawing
local INSET = 0.97          -- stay just inside the HUD's rim

-- Close to the average land colour of each tile set, so the blend is invisible.
local COLOURS = {
    day = { 172, 192, 184 },
    night = { 34, 52, 74 },
}

local cachedRect, rectAt = nil, nil

--- { x, y, w, h, round } in screen 0-1 (top-left + size), or nil. Exports are
--- serialised calls, so the answer is reused for 250 ms instead of every frame.
local function radarRect()
    local now = GetGameTimer()
    if rectAt and now - rectAt < 250 then return cachedRect end
    rectAt, cachedRect = now, nil
    if GetResourceState('lumo-ui') == 'started' then
        local ok, rect = pcall(function() return exports['lumo-ui']:GetRadarRect() end)
        if ok and type(rect) == 'table' and type(rect.x) == 'number' and type(rect.y) == 'number'
            and type(rect.w) == 'number' and type(rect.h) == 'number' and rect.w > 0 and rect.h > 0 then
            cachedRect = rect
        end
    end
    return cachedRect
end

--- Whether the radar on screen is round.
local function isRound(rect)
    if rect then return rect.round == true end
    return not Lumo.hud() and Config.Radar.shape == 'circle'
end

local minimap, roundSent, roundRefresh = nil, nil, 0

function Lumo.radarDebug()
    rectAt = nil
    local rect = radarRect()
    local s = Lumo.current()
    print(('  radar hud=%s rect=%s solidRound=%s solidSquare=%s roundClip=%s'):format(tostring(Lumo.hud()),
        rect and ('x=%.4f y=%.4f w=%.4f h=%.4f round=%s'):format(rect.x, rect.y, rect.w, rect.h, tostring(rect.round))
            or 'none', tostring(s.radarBacking), tostring(s.radarBackingSquare), tostring(roundSent)))
end

local function setRoundClip(on)
    local now = GetGameTimer()
    -- Re-assert every few seconds in case the minimap movie was reloaded.
    if on == roundSent and now < roundRefresh then return end
    minimap = minimap or RequestScaleformMovie('minimap')
    if not HasScaleformMovieLoaded(minimap) then return end
    BeginScaleformMovieMethod(minimap, 'LUMO_SET_ROUND')
    ScaleformMovieMethodAddParamBool(on)
    EndScaleformMovieMethod()
    roundSent, roundRefresh = on, now + 5000
end

CreateThread(function()
    while true do
        local onScreen = not IsPauseMenuActive() and not IsBigmapActive()
            and not IsRadarHidden() and IsMinimapRendering()
        local rect = onScreen and radarRect()
        if onScreen then setRoundClip(isRound(rect)) end

        local s = Lumo.current()
        local backing = rect and (rect.round and s.radarBacking or not rect.round and s.radarBackingSquare)
        if not backing then
            Wait(500)
        elseif rect.round and not HasStreamedTextureDictLoaded(DICT) then
            RequestStreamedTextureDict(DICT, false)
            Wait(100)
        else
            local c = COLOURS[Lumo.phase] or COLOURS.day
            local w, h = rect.w * INSET, rect.h * INSET
            SetScriptGfxDrawOrder(BEFORE_HUD)
            if rect.round then
                DrawSprite(DICT, TEXTURE, rect.x + rect.w / 2, rect.y + rect.h / 2, w, h, 0.0, c[1], c[2], c[3], 255)
            else
                DrawRect(rect.x + rect.w / 2, rect.y + rect.h / 2, w, h, c[1], c[2], c[3], 255)
            end
            SetScriptGfxDrawOrder(AFTER_HUD)
            Wait(0)
        end
    end
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    SetStreamedTextureDictAsNoLongerNeeded(DICT)
    if roundSent and minimap and HasScaleformMovieLoaded(minimap) then
        BeginScaleformMovieMethod(minimap, 'LUMO_SET_ROUND')
        ScaleformMovieMethodAddParamBool(false)
        EndScaleformMovieMethod()
    end
end)
