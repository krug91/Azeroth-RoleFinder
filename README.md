# Azeroth RoleFinder

Class and role filters for Blizzard's Looking For Group browser in **WoW Forever**.

Azeroth RoleFinder adds an icon-based filter panel to the existing LFG window. Keep Blizzard's player listings, messages and invites while narrowing the results to the players you need.

## Features

- **Class filters:** select multiple classes, or right-click a class to exclude it.
- **Role filters:** select Tank, Healer and DPS in any combination.
- **Role counters:** see how many solo players match your class and playstyle filters for each role. Players declaring multiple roles count in each role.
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

## Commands

- `/arf` — show help and the installed version.
- `/arf reset` — clear filters.
- `/arf status` — show diagnostic counters and the last filtering error, if any.

`/flfg` remains available as an alias.

## Development and checks

Current version: **0.3.19**.

Run the offline Lua 5.1 regression suite from the repository root:

```sh
lua5.1 tests/test.lua
```

The suite contains **140 checks** using a simulated WoW API and frame environment. These cover filtering, session state, scroll retention, event bursts, NEW lifetimes and hover cancellation, refresh status and player area display. Offline checks do not replace in-game validation.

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
