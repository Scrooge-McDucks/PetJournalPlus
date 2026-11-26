# Pet Journal Plus

A better pet journal for World of Warcraft, made to feel like part of the game.
A spiritual successor to PetJournal Enhanced, rebuilt from scratch for today's client.

Open it with **/pjp**, the **Journal Plus** button on the Pet Journal, or the
addon list on the minimap.

## What it does

**Collection** — every pet you own in one list.
- Search by name, species, family or breed.
- Sort by level, name, family, rarity, role or breed.
- Filter by quality, family, role (powerful, speedy, resilient, balanced),
  level range, copies owned, tradable, can battle, favorites, or "found in my
  current zone".
- Right-click a pet to summon it, favorite it, or hide its species.

**Pet card** — click a pet to see its model, quality, family, breed and role,
its current stats **and what they'll be at level 25 rare**, its abilities, and
where it comes from.

**Missing** — the pets you don't have yet, and where to get them. Filter by
source (drop, vendor, pet battle, ...) or by the zone you're standing in.

**Teams** — save the pets and abilities in your battle slots as a team, then
tie it to NPCs. When you target one of them, Pet Journal Plus asks to load the
team (or loads it straight away, if you prefer). If a saved pet has been caged
or released, your best pet of the same species stands in.

**Stats** — how much of the collection you have, pets by quality, species by
family, and lists of pets worth attention: spare copies to cage, species with
no rare copy, and pets not yet level 25.

## Options

Options > AddOns > Pet Journal Plus, or the Options button in the window:

- **When I target a team's NPC:** ask before loading, load automatically, or do nothing.
- **Button on the Pet Journal:** show or hide the Journal Plus button.
- **Show breeds:** needs the Battle Pet BreedID addon.
- **Hidden species:** show everything you hid again.

## Commands

| Command | What it does |
|---|---|
| `/pjp` | Open or close the window |
| `/pjp collection`, `missing`, `teams`, `stats` | Open a tab |
| `/pjp save <name>` | Save your battle pets as a team (or update the team with that name) |
| `/pjp load <name>` | Load a saved team |
| `/pjp list` | List your teams |
| `/pjp options` | Open the options page |

## Notes

- To read your whole collection, Pet Journal Plus briefly opens up the Pet
  Journal's filters and then puts them back exactly as you had them.
- Teams and hidden species are saved account-wide, like your pets.
- Breeds are optional. Without Battle Pet BreedID everything else still works.

## Development

The tests run the addon's real code against a fake game client, so most changes
can be checked without the game. See [tests/README.md](tests/README.md).

Releases: push a `v*` tag. GitHub Actions runs the tests, then the BigWigs
packager builds the zip and uploads it. CurseForge uploads need
`## X-Curse-Project-ID` in the TOC and a `CF_API_KEY` repository secret.

## License

MIT
