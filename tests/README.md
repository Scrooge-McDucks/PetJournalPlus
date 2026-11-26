# Pet Journal Plus tests

A test suite that runs the addon's real Lua against a stubbed World of Warcraft
client, so logic can be checked without launching the game.

These files are **development only**. `.pkgmeta` lists `tests` under `ignore`,
so the packager leaves them out of the released addon zip.

## Running

Needs [lupa](https://pypi.org/project/lupa/) (a Lua runtime embedded in Python):

```sh
python3 -m venv .venv
.venv/bin/pip install lupa
.venv/bin/python tests/run_tests.py
```

Run a subset by passing name fragments:

```sh
.venv/bin/python tests/run_tests.py core teams
```

Exit status is 0 when every assertion passes, 1 otherwise, so it drops straight
into CI.

## Layout

| File | Covers |
|---|---|
| `wow_stub.lua` | The fake game client and pet journal, plus the `H` handle tests drive it with |
| `run_tests.py` | Discovers `test_*.lua`, runs each in a fresh Lua state |
| `test_core.lua` | Saved-variable defaults, helpers, source-text parsing, stat predictions and roles, slash commands |
| `test_collection.lua` | Journal scans and filter restore, rescan timing, breeds, collection and missing-pet filters, stats |
| `test_teams.lua` | Saving and loading teams, stand-in pets, NPC assignment, the target prompt and auto-load |
| `test_ui.lua` | TOC matches the files on disk, everything compiles, the window, tabs, menus, card, journal button, options |

## How the stub works

`wow_stub.lua` installs stand-ins for every global the addon touches
(`CreateFrame`, `C_PetJournal`, `Settings`, the ScrollBox and menu APIs,
`StaticPopup_Show`, ...) and returns a handle, `H`, with assertions and a `newEnv`
that loads every file in `PetJournalPlus.toc` (in TOC order) and fires
`PLAYER_LOGIN`:

```lua
local H   = dofile(TESTS_DIR .. "/wow_stub.lua")
local ctx = H.newEnv({ db = { teamLoadMode = "auto" } })
ctx.setTarget(66352, "Aki the Chosen")   -- fires PLAYER_TARGET_CHANGED
H.eq("loaded", ctx.loadout[1].petID, "BattlePet-0-0001")
H.report()
```

The fake pet journal is a working model: its collected / not-collected, family
and search filters really hide entries from `GetNumPets` and
`GetPetInfoByIndex`, and changes queue `PET_JOURNAL_LIST_UPDATE` the way the
game fires it a frame later (`ctx.flushEvents()` delivers them). That lets the
tests prove a scan sees every pet and puts the player's filters back.

Scroll lists create one row per item and run the view's initializer on it, and
dropdowns can build their menu with `dropdown:OpenMenu()`, so tests can click
rows and menu entries exactly as a player would.

The stub uses the Lua that lupa bundles (5.4/5.5), which is stricter than the
game's Lua 5.1 in a few places (loop variables are read-only, `%d` needs an
integer). Code that passes here also runs in the game.
