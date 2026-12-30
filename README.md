# Will of the People (WoW AddOn)

An AddOn to automatically share lists of reported player with trusted parties
and get notified when a reported player is seen.

## Commands

- `/wotp` – open/close window
- `/wotp show` – open window
- `/wotp hide` – close window
- `/wotp options` – open the addon entry in Options > AddOns
- `/wotp config` – alias for `/wotp options`
- `/wotp debug on|off` – toggle in-chat debug logging for report/options API calls
- `/wotp add bot|mafia|ninja|service|potty|foul` – add current target to watchlist (does not mark reported)
- `/wotp add bot|mafia|ninja|service|potty|foul @mouseover|@target|@focus` – add mouseover/target/focus player to watchlist (does not mark reported)
- `/wotp add bot|mafia|ninja|service|potty|foul Full Name` – add named player to watchlist (does not mark reported)
- `/wotp add bot|mafia|ninja|service|potty|foul Full Name -- optional note` – add with note
- `/wotp help` – show command help

## Testing

- Static analysis: `luacheck .`
- Offline unit tests: `lua tests/run.lua`
- Full checklist: see `TESTING.md`

## UI mock rendering from real UI code

- Run: `lua tools/render_ui_mock.lua`
- Optional output path: `lua tools/render_ui_mock.lua mockups/my_ui.svg`
- The script executes `UI.lua` with a mocked WoW API and renders an SVG mockup.
