-- Settings schema, shared so the server validates what the panel sends and the
-- client can preview a draft with the same rules. Only these keys are saved;
-- everything else lives in config.lua.

Settings = {}

Settings.Schema = {
    map = { kind = 'enum', values = { 'standard', 'postals', 'streets', 'all' } },
    cycle = { kind = 'enum', values = { 'auto', 'day', 'night' } },
    dayStart = { kind = 'int', min = 0, max = 23 },
    nightStart = { kind = 'int', min = 0, max = 23 },
    playerToggle = { kind = 'bool' },
    cayo = { kind = 'bool' },
    cayoWorld = { kind = 'bool' },
    radarBacking = { kind = 'bool' },
    radarBackingSquare = { kind = 'bool' },
}

local function valid(rule, v)
    if rule.kind == 'bool' then
        return type(v) == 'boolean'
    elseif rule.kind == 'enum' then
        for _, allowed in ipairs(rule.values) do
            if v == allowed then return true end
        end
        return false
    end
    return type(v) == 'number' and v == v and v >= rule.min and v <= rule.max
end

--- Copy of `input` with every known key checked; anything missing or invalid
--- falls back to `base`, then to Config.Defaults. Unknown keys are dropped.
function Settings.sanitize(input, base)
    input = type(input) == 'table' and input or {}
    base = base or Config.Defaults
    local out = {}
    for key, rule in pairs(Settings.Schema) do
        local v = input[key]
        if key == 'map' and v == 'postal' then v = 'standard' end   -- name before 1.0.1
        if rule.kind == 'int' and type(v) == 'number' then v = math.floor(v + 0.5) end
        if not valid(rule, v) then v = base[key] end
        if not valid(rule, v) then v = Config.Defaults[key] end
        out[key] = v
    end
    return out
end

-- Optional files, keyed by name. Checked on the server so the panel only offers
-- what is actually installed.
Settings.Packs = {
    cayo = 'stream/cayo/day/lumo_cayo.ytd',
    cayoNight = 'stream/cayo/night/lumo_cayo_n.ytd',
    night = 'stream/night/ytd/nm_minimap_0_0.ytd',
    streets = 'stream/streets/day/lsd_minimap_0_0.ytd',
    streetsNight = 'stream/streets/night/lsn_minimap_0_0.ytd',
    postals = 'stream/postals/day/lpd_minimap_0_0.ytd',
    postalsNight = 'stream/postals/night/lpn_minimap_0_0.ytd',
    all = 'stream/all/day/lad_minimap_0_0.ytd',
    allNight = 'stream/all/night/lan_minimap_0_0.ytd',
}

-- Each map's tile sets: the pack that must be installed and the dictionary
-- prefix, by day and by night. Standard day is the stock-named tiles (false).
Settings.Maps = {
    standard = { day = false, night = { pack = 'night', prefix = 'nm_' } },
    postals = { pack = 'postals', day = 'lpd_', night = { pack = 'postalsNight', prefix = 'lpn_' } },
    streets = { pack = 'streets', day = 'lsd_', night = { pack = 'streetsNight', prefix = 'lsn_' } },
    all = { pack = 'all', day = 'lad_', night = { pack = 'allNight', prefix = 'lan_' } },
}

Settings.StateKey = 'lumoPostalmap'

function Settings.log(message)
    if Config.Debug then print('[lumo-postalmap] ' .. tostring(message)) end
end
