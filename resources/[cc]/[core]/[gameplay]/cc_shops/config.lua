CC_SHOPS_CONFIG = {}

CC_SHOPS_CONFIG.CurrencySymbol = '£'
CC_SHOPS_CONFIG.InteractDistance = 2.2
CC_SHOPS_CONFIG.MaxServerDistance = 6.5
CC_SHOPS_CONFIG.PurchaseCooldownSeconds = 1.0

-- Purchases are persisted by the first-party cc_inventory resource.
CC_SHOPS_CONFIG.UseInventoryExport = true

CC_SHOPS_CONFIG.Categories = {
    convenience = {
        label = '24/7 Supermarket',
        subtitle = 'Everyday essentials, refreshments, and snacks',
        blip = { sprite = 52, colour = 2, scale = 0.75, label = '24/7 Supermarket' },
        pedModel = 'mp_m_shopkeep_01',
        items = {
            { id = 'water_bottle', label = 'Still Spring Water', price = 2.50, type = 'consumable', heal = 5, armour = 0, description = '500ml chilled Scottish spring water.' },
            { id = 'cola_can', label = 'Fizzy Cola Can', price = 3.00, type = 'consumable', heal = 5, armour = 0, description = '330ml ice-cold caffeinated soft drink.' },
            { id = 'meal_deal', label = 'Classic Meal Deal', price = 6.50, type = 'consumable', heal = 20, armour = 0, description = 'Sandwich, crisps, and a cold drink.' },
            { id = 'sausage_roll', label = 'Warm Sausage Roll', price = 4.00, type = 'consumable', heal = 15, armour = 0, description = 'Freshly baked flaky pastry.' },
            { id = 'coffee_cup', label = 'Takeaway Flat White', price = 3.75, type = 'consumable', heal = 8, armour = 0, description = 'Double-shot espresso with steamed milk.' },
            { id = 'cigarette_pack', label = 'Pack of Cigarettes', price = 14.50, type = 'item', description = 'Standard 20-pack.' }
        }
    },
    hardware = {
        label = 'YouTool Hardware',
        subtitle = 'Tools, vehicle maintenance, and trade supplies',
        blip = { sprite = 402, colour = 47, scale = 0.75, label = 'Hardware Store' },
        pedModel = 's_m_y_construct_01',
        items = {
            { id = 'repair_kit', label = 'Vehicle Repair Kit', price = 85.00, type = 'repair', description = 'Restores basic engine health on broken-down vehicles.' },
            { id = 'cleaning_kit', label = 'Microfibre Wash Kit', price = 20.00, type = 'clean', description = 'Removes dirt and grime from vehicle bodywork.' },
            { id = 'lockpick', label = 'Tension Lockpick Set', price = 45.00, type = 'item', description = 'Precision steel picks for mechanical locks.' },
            { id = 'torch_light', label = 'Heavy-Duty Torch', price = 25.00, type = 'weapon', weapon = 'WEAPON_FLASHLIGHT', ammo = 0, description = 'High-lumen aluminium hand torch.' },
            { id = 'crowbar', label = 'Steel Pry Bar', price = 35.00, type = 'weapon', weapon = 'WEAPON_CROWBAR', ammo = 0, description = 'Forged steel wrecking bar.' },
            { id = 'jerry_can', label = '20L Petrol Can', price = 40.00, type = 'weapon', weapon = 'WEAPON_PETROLCAN', ammo = 4500, description = 'Approved emergency fuel container.' }
        }
    },
    ammunation = {
        label = 'Ammu-Nation',
        subtitle = 'Licensed sporting goods, personal defence, and ammunition',
        blip = { sprite = 110, colour = 1, scale = 0.75, label = 'Ammu-Nation' },
        pedModel = 's_m_y_ammucity_01',
        items = {
            { id = 'body_armour', label = 'Kevlar Vest', price = 350.00, type = 'consumable', heal = 0, armour = 100, description = 'NIJ Level IIIA concealable ballistic vest.' },
            { id = 'knife', label = 'Hunting Knife', price = 95.00, type = 'weapon', weapon = 'WEAPON_KNIFE', ammo = 0, description = 'Fixed-blade stainless utility knife.' },
            { id = 'bat', label = 'Alloy Baseball Bat', price = 75.00, type = 'weapon', weapon = 'WEAPON_BAT', ammo = 0, description = 'Regulation sporting bat.' },
            { id = 'pistol_9mm', label = '9mm Semi-Auto Pistol', price = 1250.00, type = 'weapon', weapon = 'WEAPON_PISTOL', ammo = 60, description = 'Standard 9mm handgun with 60 rounds.' },
            { id = 'sns_pistol', label = 'Compact .45 Pistol', price = 950.00, type = 'weapon', weapon = 'WEAPON_SNSPISTOL', ammo = 48, description = 'Sub-compact pistol with 48 rounds.' },
            { id = 'pump_shotgun', label = '12-Gauge Pump Shotgun', price = 2400.00, type = 'weapon', weapon = 'WEAPON_PUMPSHOTGUN', ammo = 32, description = '12-gauge sporting shotgun with 32 shells.' }
        }
    },
    pharmacy = {
        label = 'Chemist & Pharmacy',
        subtitle = 'First aid supplies and over-the-counter remedies',
        blip = { sprite = 51, colour = 3, scale = 0.75, label = 'Pharmacy' },
        pedModel = 's_m_m_doctor_01',
        items = {
            { id = 'bandage', label = 'Sterile Bandage Roll', price = 12.00, type = 'consumable', heal = 25, armour = 0, description = 'Dresses minor cuts and abrasions.' },
            { id = 'first_aid_kit', label = 'Trauma First Aid Kit', price = 65.00, type = 'consumable', heal = 75, armour = 0, description = 'Comprehensive medical kit for serious injuries.' },
            { id = 'painkillers', label = 'Paracetamol Tablets', price = 8.50, type = 'consumable', heal = 15, armour = 0, description = 'Fast-acting pain relief.' }
        }
    },
    blackmarket = {
        label = 'Back-Alley Dealer',
        subtitle = 'Unmarked goods — cash only, no questions asked',
        blip = nil,
        pedModel = 'g_m_y_lost_01',
        cashOnly = true,
        items = {
            { id = 'advanced_lockpick', label = 'Hardened Lockpick Kit', price = 250.00, type = 'item', description = 'Reinforced alloy picks.' },
            { id = 'switchblade', label = 'Folding Stiletto', price = 320.00, type = 'weapon', weapon = 'WEAPON_SWITCHBLADE', ammo = 0, description = 'Concealable spring blade.' },
            { id = 'heavy_pistol', label = 'Heavy .45 Sidearm', price = 3800.00, type = 'weapon', weapon = 'WEAPON_HEAVYPISTOL', ammo = 72, description = 'High-calibre unmarked handgun.' },
            { id = 'micro_smg', label = 'Compact Machine Pistol', price = 7500.00, type = 'weapon', weapon = 'WEAPON_MICROSMG', ammo = 120, description = 'Automatic compact firearm with 120 rounds.' }
        }
    }
}

CC_SHOPS_CONFIG.Locations = {
    -- 24/7 Supermarkets
    { id = '247_strawberry', category = 'convenience', coords = vector4(24.47, -1347.36, 29.50, 271.0) },
    { id = '247_grove', category = 'convenience', coords = vector4(-47.02, -1758.61, 29.42, 45.0) },
    { id = '247_mirror_park', category = 'convenience', coords = vector4(1164.81, -323.62, 69.21, 100.0) },
    { id = '247_vinewood', category = 'convenience', coords = vector4(372.55, 326.47, 103.57, 255.0) },
    { id = '247_sandy', category = 'convenience', coords = vector4(1960.21, 3740.02, 32.34, 300.0) },
    { id = '247_paleto', category = 'convenience', coords = vector4(1728.05, 6415.08, 35.04, 243.0) },

    -- YouTool Hardware
    { id = 'hw_mega_mall', category = 'hardware', coords = vector4(46.52, -1749.55, 29.63, 50.0) },
    { id = 'hw_youtool', category = 'hardware', coords = vector4(2748.08, 3472.76, 55.67, 250.0) },

    -- Ammu-Nation
    { id = 'ammu_pillbox', category = 'ammunation', coords = vector4(22.56, -1105.54, 29.80, 160.0) },
    { id = 'ammu_cypress', category = 'ammunation', coords = vector4(842.40, -1035.28, 28.19, 0.0) },
    { id = 'ammu_hawick', category = 'ammunation', coords = vector4(253.85, -50.56, 69.94, 70.0) },
    { id = 'ammu_sandy', category = 'ammunation', coords = vector4(1692.62, 3760.91, 34.71, 227.0) },
    { id = 'ammu_paleto', category = 'ammunation', coords = vector4(-331.35, 6084.93, 31.45, 225.0) },

    -- Pharmacies
    { id = 'pharm_pillbox', category = 'pharmacy', coords = vector4(311.21, -594.08, 43.28, 340.0) },
    { id = 'pharm_strawberry', category = 'pharmacy', coords = vector4(93.85, -226.42, 54.66, 340.0) },

    -- Black Market
    { id = 'bm_docks', category = 'blackmarket', coords = vector4(707.31, -966.91, 30.41, 180.0) }
}
