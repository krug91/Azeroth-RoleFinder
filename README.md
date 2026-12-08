# Azeroth RoleFinder

Class and role filters for Blizzard's Looking For Group browser in **WoW Forever**.

Azeroth RoleFinder adds an icon-based filter panel to the existing LFG window. Keep Blizzard's player listings, messages and invites while narrowing the results to the players you need.

## Features

- **Class filters:** select multiple classes, or right-click a class to exclude it.
- **Role filters:** select Tank, Healer and DPS in any combination.
- **Role counters:** see how many solo players match your class and playstyle filters for each role. Players declaring multiple roles count in each role.
- **Friends and guildmates:** small blue friend and green guild icons appear next to solo players' names when Blizzard reports those relationships. Hover an icon for its meaning. Both can appear together; group advertisements and your own listing are not marked.
- **Recently grouped:** a small clock beside a solo player's activity opens a tooltip listing dungeons you shared in the last seven days. It shows the latest shared visit for each dungeon, newest first. Long activity labels truncate before the clock reaches the roles; name and level spacing is unaffected.
- **Playstyle filters:** multi-select buttons with labels supplied by the game. Collapse the Styles section while keeping its filters active.
- **Player locations:** see the last area reported by LFG. Blue means another zone, green means the same zone as you. Hover for the full area name and explanation. Group advertisements do not show locations.
- **NEW highlights:** identify newly observed players matching your filters after a refresh. Highlights clear after one second of hover, a click, or 15 seconds. The first loaded list is a baseline.
- **Last-refresh indicator:** see how long it has been since the last successful search response.
- **Compact controls:** reduce the filter panel size without shrinking the player rows.

The addon filters results already returned by Blizzard. It does **not** automatically refresh searches, send messages or invite players. Area information does not indicate distance to the dungeon.

## Compatibility

Designed for **WoW Forever 1.60.1**, Interface **16001**, using Blizzard's native LFG browser. Addons that replace or also modify that browser may conflict.

## Installation

1. Close World of Warcraft.
2. Copy the `AzerothRoleFinder` directory into `_forever_/Interface/AddOns/`.
3. Check that the TOC is at `_forever_/Interface/AddOns/AzerothRoleFinder/AzerothRoleFinder.toc`.
4. If upgrading from the old addon folder name, remove `ForeverLFGFilters` from AddOns so both copies do not load together.
5. Start WoW, enable **Azeroth RoleFinder** in the AddOns menu, and open Looking For Group → Browse.

If you download this repository as a ZIP, extract it and copy **only the inner `AzerothRoleFinder` directory** into AddOns. Do not copy the repository wrapper or `tests` directory.

## Controls

| Control | Action |
| --- | --- |
| Left-click a class or role | Toggle inclusion |
| Right-click a class | Toggle exclusion, shown by a red X |
| Styles | Expand/collapse playstyle choices |
| New matches | Show/hide NEW markers |
| Compact | Shrink the filter controls |
| Reset | Clear filters and restore default display options |

No selected classes means all classes; no selected roles means all roles. Choices within a filter use OR, while class, role and playstyle filters combine with AND. For example, Priest + Shaman together with Healer shows healers from either class.

Active filters target individual **Players** listings and hide **Groups**. Reset restores both. Settings survive `/reload` within the session and start clean on a fresh login.

Dungeon history is saved separately per character and persists across logins.
Collection works with the LFG window closed. It requires a grouped player inside
a `party` instance and a connected groupmate whom the client reports visible and
in the same party shard. An invitation, group membership alone, an outdoor quest
group, a raid instance, or unknown/restricted presence data never creates a visit.
The dungeon name and ID come from `GetInstanceInfo`; no boss completion is inferred.
A small check runs every 30 seconds only while grouped inside a dungeon, to catch
members who zone in later. No searches or addon messages are sent.

Entries expire after seven days. Saved data is bounded to the 500 most recent
players and 64 dungeons per player; the tooltip shows the latest eight dungeons
and a count if there are more. History starts when this feature is installed and
cannot reconstruct previous runs. Client presence APIs still need in-game validation.

## Commands

- `/arf` — show help and the installed version.
- `/arf reset` — clear filters.
- `/arf status` — show diagnostic counters and the last filtering error, if any.
- `/arf demo` — toggle a visual preview of friend, guild and recently grouped icons.
- `/arf demo on` / `/arf demo off` — explicitly enable or disable that preview.

`/flfg` remains available as an alias.

For the demo, open LFG with individual player results, then enter `/arf demo`.
The header and tooltips show **[DEMO]**. Existing visible solo rows illustrate
both social icons, friend only, guild only and no badges; the first example
also has a three-dungeon history. Another example has ten dungeons to preview
the eight-line tooltip limit and the additional-dungeon count. Hover the icons
to inspect their tooltips. No synthetic results are inserted into the list.

This changes decorations only: player names, result data, filters, selection and
scroll position stay intact. The preview does not save example relationships or
visits, create timers, or send messages/searches. Real history collection remains
independent. `/arf demo off` restores actual indicators; a UI reload or fresh
login also starts with demo disabled. The demo tests appearance, not whether the
client's dungeon presence APIs work during a real run.

## Development and checks

Current version: **0.3.19**.

Run the offline Lua 5.1 regression suite from the repository root:

```sh
lua5.1 tests/test.lua
```

The suite contains **216 checks** using a simulated WoW API and frame environment. These cover filtering, session state, scroll retention, event bursts, NEW lifetimes and hover cancellation, refresh status, player area display, friend/guild badges, dungeon history, and demo isolation with restoration of real indicators and layout. Offline checks do not replace in-game validation.

You can optionally run against Blizzard's actual `LFGBrowseMixin:UpdateResults` function by supplying a local UI source file:

```sh
lua5.1 tests/test.lua AzerothRoleFinder /path/to/Blizzard_LFGVanilla_Browse.lua
```

## Bug reports

Open a GitHub issue with your addon version, steps to reproduce and the exact error text or a screenshot. For Lua errors, enable `/console scriptErrors 1`, reload the UI and reproduce the problem.

## CI and releases

GitHub Actions checks Lua 5.1 syntax, runs the regression suite, builds the ZIP,
and tests the packaged addon on pushes to `main`, pull requests and version tags.
It also checks that the ZIP has the correct folder structure and runtime files.
The workflow can be run manually without publishing.

Version tags publish to GitHub Releases and CurseForge project **1861019** only
after every check passes. A branch push does not publish a release.

One-time setup:

1. Add a CurseForge upload token as the repository Actions secret `CF_API_TOKEN`.
2. Disable the old CurseForge packaging webhook in GitHub and select **No automatic
   packaging** in CurseForge. GitHub Actions now owns packaging and publishing;
   leaving the old webhook active would bypass CI and create duplicate uploads.
3. Keep GitHub Actions enabled. GitHub release authentication uses the automatic
   `GITHUB_TOKEN`; no personal GitHub token is required.

For each new release, update `## Version` in the TOC, the version displayed by
`Main.lua`, and the current version in this README. Commit and push those changes,
then create an annotated tag matching the TOC version:

```sh
# Example for the next release, after updating the version to 0.3.20:
git tag -a v0.3.20 -m "Azeroth RoleFinder 0.3.20"
git push origin v0.3.20
```

Tags with `-alpha` or `-beta` publish prereleases. CurseForge can still review
uploaded files before making them available. Check the Actions run and both
destinations before retrying a failed publish: uploads to the two services are
not atomic, so one destination may already have the release.

## License

No open-source license has been selected yet.
