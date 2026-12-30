# Testing Guide

This addon uses a layered testing strategy:

1. Static checks (`luacheck`)
2. Offline Lua unit tests for pure/state logic
3. In-game integration QA checklist

## 1) Static checks

From addon root:

```sh
luacheck .
```

Config is in `.luacheckrc`, with WoW globals pre-declared to reduce false positives.

## 2) Unit tests (offline)

From addon root:

```sh
lua tests/run.lua
```

Notes:
- If system `luaunit` exists, it will be used.
- If not, tests automatically fall back to `tests/luaunit_lite.lua`.

Current suites:
- `tests/test_pure.lua`
  - Name normalization
  - Template rendering
  - Payload sanitize/split
  - Sorting helper
- `tests/test_db.lua`
  - Watchlist create/update behavior
  - Seen/report transitions
  - Trusted-player add/remove behavior
  - Ordered-index behavior
- `tests/test_comm.lua`
  - Payload serialization sanitation
  - Addon message acceptance/rejection gates

## 3) In-game integration checklist

Use at least two clients/accounts for comms tests when possible.

### Startup / persistence
- [ ] `/reload` with existing saved vars loads without errors.
- [ ] Settings + watch entries persist across relog/reload.

### Watchlist + reporting flow
- [ ] Quick add buttons (B/M/S/P/F) create/update entries.
- [ ] `/wotp add bot|mafia|ninja|service|potty|foul` adds current target when no name is provided.
- [ ] `/wotp add ... @mouseover` adds hovered player.
- [ ] `/wotp add ... Full Name` accepts Forever-style two-part names.
- [ ] `/wotp add ... Full Name -- note text` stores note text.
- [ ] `!` button secure-targets when possible; otherwise fallback popup contains `/targetexact Full Name`.
- [ ] Manual Blizzard report completion emits `REPORT_PLAYER_RESULT` and marks entry as reported-by-local.
- [ ] Template tokens `{player}` and `{category}` render correctly.

### Detection sources
- [ ] Target detection marks seen on watched player.
- [ ] Mouseover detection marks seen on watched player.
- [ ] Nameplate added/removed detection marks seen on watched player.
- [ ] Nearby periodic scan catches a watched player that appears after list load.
- [ ] Group roster updates (party/raid) mark seen.
- [ ] Unit spellcast events trigger detection when a nearby watched player casts.
- [ ] Local chat author messages (including whispers) trigger detection.


### Alerts
- [ ] Pending (unreported) watched player triggers minimap alert/pulse.
- [ ] Reporting watched player clears pending alert state.
- [ ] Visible warnings toggle works.
- [ ] Loud warning toggle works.

### Sharing controls
- [ ] Guild share on/off behaves correctly.
- [ ] Party share on/off behaves correctly.
- [ ] Raid share on/off behaves correctly.
- [ ] Trusted whisper share on/off behaves correctly.
- [ ] Untrusted whispers are ignored.
- [ ] Trusted whispers are accepted.

### UI sanity
- [ ] Main window opens/closes via `/wotp` and minimap click.
- [ ] Header button toggles between watchlist tab and options tab inside the main window.
- [ ] Addon appears under Options > AddOns and its panel button opens main/options tab.
- [ ] Watch rows display name/type/seen time correctly.
- [ ] Template edits save and persist.
- [ ] Trusted add/remove updates trusted list.
- [ ] Minimap icon drag stays on minimap ring and never free-moves.
- [ ] Minimap icon hover tooltip shows addon name.

## Debugging aids (in game)

Recommended tools/commands:
- BugGrabber + BugSack (runtime Lua errors)
- `/eventtrace` (event flow)
- `/fstack` (frame debug)
