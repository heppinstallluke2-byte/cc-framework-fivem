# cc_lib

First-party shared helpers for Capital Creed resources. This resource has no framework, database, or UI dependency.

## Load order

Keep `ensure cc_lib` in the active txData profile's `server.cfg` before every resource that calls a `cc_lib` export. Load `cc_core` and dependent resources after it.

## Exports

Available on both server and client:

- `GetLib()`
- `IsNumber(value)`
- `IsString(value, maximumLength?)`
- `DeepCopy(value)`
- `FormatCurrency(amount)` — returns a GBP-formatted string, or `nil, error` for invalid input.
- `SanitizeInput(value, maximumLength?)`

Client exports:

- `RegisterClientCallback(name, callback)` — name must begin with `cc_`; returns `true` or `false, error`.
- `TriggerServerCallback(name, callback, ...)` — response callback receives `(succeeded, result)`; returns the request ID or `false, error`.
- `Notify(message, kind?)` — `kind` may be `inform`, `success`, `warning`, or `error`.

Server exports:

- `RegisterServerCallback(name, callback)` — callback receives `(source, ...)`; returns `true` or `false, error`.
- `TriggerClientCallback(playerId, name, callback, ...)` — response callback receives `(succeeded, result)`; returns request ID or `false, error`.
- `CooldownAdd(playerId, cooldownName, durationSeconds)` — returns a boolean.
- `CooldownCheck(playerId, cooldownName)` — returns true when no active cooldown exists.
- `Notify(playerId, message, kind?)`.

## Network events

These are internal transport events; call the callback exports rather than triggering them directly.

- `cc_lib:server:callbackRequest`
- `cc_lib:server:clientCallbackResponse`
- `cc_lib:client:callbackRequest`
- `cc_lib:client:callbackResponse`
- `cc_lib:client:notify`

Server callback implementations remain responsible for validating arguments, permissions, and gameplay state. The generic callback transport rate-limits requests and never performs gameplay mutations itself.
