CC_ADMIN_CONFIG = {
    CommandName = 'admin',
    DefaultKeybind = 'F10',
    CurrencySymbol = '£',

    -- Minimum cc_core permission group required to open the panel at all
    MinOpenGroup = 'moderator',

    -- Per-action permission requirements (validated strictly on the server via exports.cc_core:HasPermission)
    Permissions = {
        open             = 'moderator',
        noclip           = 'moderator',
        godmode          = 'admin',
        invisible        = 'admin',
        blips_names      = 'moderator',
        infinite_ammo    = 'admin',
        heal_self        = 'moderator',
        teleport_wp      = 'moderator',
        goto_player      = 'moderator',
        bring_player     = 'moderator',
        freeze_player    = 'moderator',
        heal_player      = 'moderator',
        revive_player    = 'moderator',
        kick_player      = 'moderator',
        warn_player      = 'moderator',
        ban_player       = 'admin',
        spectate_player  = 'moderator',
        give_money       = 'admin',
        set_group        = 'owner',
        spawn_vehicle    = 'admin',
        repair_vehicle   = 'moderator',
        delete_vehicle   = 'moderator',
        approve_vehicle  = 'admin',
        announce         = 'admin'
    },

    -- Valid permission groups shown in the Set Group selector
    Groups = {
        'user',
        'moderator',
        'admin',
        'owner',
        'superadmin'
    },

    -- Maximum single GBP grant per click to prevent accidental typos
    MaxMoneyGrant = 1000000,

    -- NoClip movement speeds
    NoClip = {
        NormalSpeed = 1.2,
        FastMultiplier = 3.0,
        SlowMultiplier = 0.35
    },

    VehicleCategories = {
        game = {
            label = 'GTA V vehicle approval list',
            vehicles = {}
        },
        wl = {
            label = 'WL-Vehicles',
            vehicles = {}
        },
        land = {
            label = 'Land',
            vehicles = {
                { label = 'Adder', model = 'adder', type = 'land' },
                { label = 'Sultan RS', model = 'sultanrs', type = 'land' },
                { label = 'Bati 801', model = 'bati', type = 'land' },
                { label = 'Sanchez', model = 'sanchez', type = 'land' }
            }
        },
        air = {
            label = 'Air',
            vehicles = {
                { label = 'Buzzard', model = 'buzzard2', type = 'air' },
                { label = 'Maverick', model = 'maverick', type = 'air' },
                { label = 'Police Helicopter', model = 'polmav', type = 'air' }
            }
        },
        sea = {
            label = 'Sea',
            vehicles = {
                { label = 'Dinghy', model = 'dinghy', type = 'sea' },
                { label = 'Jet Ski', model = 'seashark', type = 'sea' },
                { label = 'Police Predator', model = 'predator', type = 'sea' }
            }
        },
        nhs = {
            label = 'NHS Fleet',
            vehicles = {
                { label = 'NHS Ambulance', model = 'ambulance', type = 'nhs' },
                { label = 'NHS Air Ambulance', model = 'polmav', type = 'nhs' }
            }
        },
        police = {
            label = 'Police Fleet',
            vehicles = {
                { label = 'Police Cruiser', model = 'police', type = 'police' },
                { label = 'Police Cruiser 2', model = 'police2', type = 'police' },
                { label = 'Police Interceptor', model = 'police3', type = 'police' },
                { label = 'Unmarked Police', model = 'police4', type = 'police' },
                { label = 'Police Bike', model = 'policeb', type = 'police' },
                { label = 'Police Helicopter', model = 'polmav', type = 'police' },
                { label = 'Police Predator', model = 'predator', type = 'police' }
            }
        }
    },

    -- Server-side spawn allowlist. Keep this in sync with VehicleCategories.
    QuickVehicles = {
        { label = 'Adder', model = 'adder' },
        { label = 'Sultan RS', model = 'sultanrs' },
        { label = 'Bati 801', model = 'bati' },
        { label = 'Sanchez', model = 'sanchez' },
        { label = 'Buzzard', model = 'buzzard2' },
        { label = 'Maverick', model = 'maverick' },
        { label = 'Police Helicopter', model = 'polmav' },
        { label = 'Dinghy', model = 'dinghy' },
        { label = 'Jet Ski', model = 'seashark' },
        { label = 'Police Predator', model = 'predator' },
        { label = 'NHS Ambulance', model = 'ambulance' },
        { label = 'Police Cruiser', model = 'police' },
        { label = 'Police Cruiser 2', model = 'police2' },
        { label = 'Police Interceptor', model = 'police3' },
        { label = 'Unmarked Police', model = 'police4' },
        { label = 'Police Bike', model = 'policeb' }
    }
}
