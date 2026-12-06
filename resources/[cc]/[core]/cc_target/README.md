# cc_target

Standalone third-eye targeting for FiveM. Hold **Left Alt**, look at something, click an option.

- No `ox_lib` needed. Fonts and icons are bundled, so the NUI works offline.
- Same exports, option fields, convars and hotkey behaviour as `ox_target`, plus the `qtarget` / `qb-target` exports.
- `provide 'ox_target'` and `provide 'qtarget'`, so existing scripts keep calling `exports.ox_target:...` unchanged.

## Install

1. Remove the original `ox_target` / `qtarget` / `qb-target` resources (they would clash with `provide`).
2. Drop `cc_target` into `resources/`, then `ensure cc_target` before the scripts that register targets.
3. Needs OneSync (same as ox_target).

Groups and items filters pick up whatever is running, in any start order: **cc_core**, ox_inventory, ESX, QBCore, Qbox, ND_Core.
For cc_core, `groups = 'admin'` follows its hierarchy (admin, owner and superadmin all match). cc_core has no items, so `items` needs ox_inventory, ESX or QBCore.

## Convars (same names as ox_target)

| Convar | Default | |
| --- | --- | --- |
| `ox_target:defaultHotkey` | `LMENU` | Default key (players can rebind in settings) |
| `ox_target:toggleHotkey` | `0` | `1` = press to toggle instead of hold |
| `ox_target:leftClick` | `1` | `1` = left click selects, `0` = right click |
| `ox_target:drawSprite` | `24` | Max zone dots drawn at once, `0` disables |
| `ox_target:defaults` | `1` | `0` removes the built-in door / hood / trunk options |
| `ox_target:debug` | `0` | `1` adds test targets near Mission Row and outlines entities |
| `ox:locale` | `en` | Language for the built-in labels |

## Exports (client)

```lua
exports.ox_target:addGlobalPed(options)      exports.ox_target:removeGlobalPed(names)
exports.ox_target:addGlobalVehicle(options)  exports.ox_target:removeGlobalVehicle(names)
exports.ox_target:addGlobalObject(options)   exports.ox_target:removeGlobalObject(names)
exports.ox_target:addGlobalPlayer(options)   exports.ox_target:removeGlobalPlayer(names)
exports.ox_target:addGlobalOption(options)   exports.ox_target:removeGlobalOption(names)
exports.ox_target:addModel(models, options)  exports.ox_target:removeModel(models, names?)
exports.ox_target:addEntity(netIds, options) exports.ox_target:removeEntity(netIds, names?)
exports.ox_target:addLocalEntity(entities, options)  exports.ox_target:removeLocalEntity(entities, names?)
exports.ox_target:addBoxZone({ coords, size, rotation, debug, drawSprite, options, name? })
exports.ox_target:addSphereZone({ coords, radius, debug, drawSprite, options, name? })
exports.ox_target:addPolyZone({ points, thickness, debug, drawSprite, options, name? })
exports.ox_target:zoneExists(idOrName)       exports.ox_target:removeZone(idOrName)
exports.ox_target:disableTargeting(bool)     exports.ox_target:isActive()
```

`options` is one option table or an array of them. Re-adding an option with the same `name` from the same resource replaces it. Everything a resource added is removed when that resource stops.

### Option fields

`name`, `label`, `icon` (Font Awesome 6 class string), `iconColor`, `distance` (default 7), `bones` (string or table), `offset`, `absoluteOffset`, `offsetSize`, `groups`, `items`, `anyItem`, `canInteract(entity, distance, coords, name, bone)`, `menuName`, `openMenu`, and one action: `onSelect`, `export`, `event`, `serverEvent` or `command`. Extra fields are passed back to the callback.

```lua
exports.ox_target:addModel(`prop_atm_01`, {
    {
        name = 'atm_use',
        icon = 'fa-solid fa-credit-card',
        label = 'Use ATM',
        distance = 1.5,
        onSelect = function(data) print(data.entity, data.coords) end,
    },
    {
        name = 'atm_staff',
        icon = 'fa-solid fa-screwdriver-wrench',
        label = 'Service ATM',
        groups = 'moderator',
    },
})
```

Nested menus: give an option `openMenu = 'my_menu'` and other options `menuName = 'my_menu'`. A "Go back" entry is added for you.

## Notes

- Box zone `rotation` is a heading in degrees, same as `GetEntityHeading`. Check it against a box zone you already use.
- Option labels are shown as plain text, never parsed as HTML.
- ox_core group filters are not bridged (they need ox_lib). Options with `groups` stay visible there.
- Event names (`ox_target:debug`, `ox_target:removeEntity`, ...) and the `+ox_target` keybind keep their original names so existing scripts and player keybinds carry over. Renaming the folder is safe.

## Credits

Behaviour, defaults and the NUI design follow [ox_target](https://github.com/overextended/ox_target) by Overextended (MIT, see `LICENSE`). Locale files come from that project. Font Awesome Free 6.7.2 and Nunito are bundled under `web/vendor/` with their own licenses.
