# Azeroth RoleFinder

Class and role filters for Blizzard's Looking For Group browser in **WoW Forever**.

Azeroth RoleFinder adds an icon-based filter panel to the existing LFG window. Find individual players by class and role, or groups with available positions for the roles you select, while keeping Blizzard's messages and invites.

## Features

- **Players / Groups:** icon-and-text buttons switch between individual players and groups with open role positions. A single-person icon identifies Players, three people identify Groups, and the active mode has a gold icon and border. Each mode remembers its own filters for the session.
- **Class filters:** in Players, select multiple classes, or right-click a class to exclude it. The selectable class row is hidden in Groups.
- **Exclude my class:** the compact class icon after the Needs role counters hides group listings that already include your character's class. A red X shows exclusion is active; hover for the class name and explanation. Checks every listed member, combines with Needs and Styles, and updates when Blizzard updates a listing. Groups with incomplete class data stay hidden while the option is enabled.
- **Role filters:** select Tank, Healer and DPS in any combination.
- **Role counters:** in Players, count matching solo players by declared role. In Groups, count groups with an available position for each role. Counts respect the mode's other filters and ignore the selected role; a listing may count under multiple roles.
- **Friends and guildmates:** small blue friend and green guild icons appear next to solo players' names when Blizzard reports those relationships. Hover an icon for its meaning. Both can appear together; group advertisements and your own listing are not marked.
- **Recently grouped:** a small clock beside a solo player's activity opens a tooltip listing dungeons you shared in the last seven days. It shows the latest shared visit for each dungeon, newest first. Long activity labels truncate before the clock reaches the roles; name and level spacing is unaffected.
- **Playstyle filters:** multi-select buttons with labels supplied by the game. Collapse the Styles section while keeping its filters active.
- **Player locations:** see the last area reported by LFG. Blue means another zone, green means the same zone as you. Hover for the full area name and explanation. Group advertisements do not show locations.
- **NEW highlights:** identify newly observed players or groups matching the current mode's filters after a refresh. New matches appear first within their native category, with your own listing kept in its native position. Highlights clear after one second of hover, a click, or 15 seconds; promoted rows keep their position until the next result refresh. Turning New matches off restores Blizzard's order. The first loaded list is a baseline. Changing filters, switching modes, filling a role slot, updating a roster or transferring leadership does not make an already observed group NEW.
- **Last-refresh indicator:** see how long it has been since the last successful search response.
- **Quick Whisper:** a small envelope beside individual players or group leaders opens a review with a prepared message. Optionally send immediately on envelope click. Confirmed Quick Whisper messages turn the envelope green for ten minutes; hover for the text and age. Blizzard's Send Message remains independent.
- **Whisper templates:** use separate Players and Groups tabs, Simple/Friendly/Short suggestions and a live preview. Players messages are plain-text invitations; Groups keeps the existing `{activity}` / `{role}` placeholders. One Save saves both drafts; Cancel discards unsaved edits in both tabs.
- **Filter summary tooltip:** hover the summary at the bottom left of the card to see full class/role choices, class exclusions and playstyles, including collapsed Styles. Groups shows its own Needs, class exclusion and styles.
- **Empty-result guidance:** if active filters hide all existing listings in the selected mode, the result area suggests changing those filters and offers Reset filters. A genuine zero-result search keeps Blizzard's normal message; searching and failed searches do not show filter advice.
- **First-use tour:** a one-time account-wide welcome offers eight guided steps: Players/Groups, current-mode filters, Collapse/Pause, where to open Quick Whisper from the highlighted addon gear, the live Quick Whisper Players tab, the Groups tab, shared Save/send behavior, and Favorite activities. Back, Next, Skip and Done are available. Replay with **Start tour** in the gear menu. The tour temporarily expands a collapsed card and restores it when closed. The actual editor UI runs in an isolated demo with suggestions, live preview and the existing Groups tokens. Save is disabled and guarded; examples are discarded on exit. Saved messages and any open normal editor drafts remain untouched. Back, Skip, Cancel, Escape and browser close clean up the demo. No filters change and nothing is sent.
- **Favorite activities:** select one or more activities in Blizzard's dropdown, then use the star to save each one for this character. If all selected activities are already favorites, the star removes them; a mixed selection saves the missing favorites and keeps existing ones. In the arrow menu, checking or unchecking immediately updates Blizzard's selection and starts one native search per click. There is no separate Search button or temporary draft. Unchecking the last activity or using **Clear selection** clears the native activity selection and searches all available activities in the current category. Picking another category replaces the previous category's choices. Native non-favorite selections are retained within the same category and shown in the menu. Saved favorites remain per character across logins, and addon Class/Role/Styles filters remain unchanged. Unchecking an active activity does not delete its saved favorite; use the star or **Remove a favorite** for that. Unavailable entries stay saved; selected unavailable entries can be unchecked. While a native search is in flight, further selection clicks are disabled; the open menu refreshes when the search finishes, without queued background searches. Batch saves are atomic and capped at 100 entries.
- **Collapse filters:** the +/- button beside the title keeps the current mode, summary, count, refresh age and settings visible while making more room for results. All filters stay active. A gold funnel beside + indicates selected active filters; it turns gray while paused. Hover for the current mode's complete selections. The funnel hides when expanded or no filters are selected. Expand to switch modes or edit selections.
- **Pause filters:** the gear checkbox temporarily bypasses filters for the current Players or Groups mode. An orange summary and **Resume** button make the pause visible; choices remain intact. Each mode pauses independently. Pause and Collapse survive `/reload`, then reset on a fresh login.
- **Display settings:** a small gear beside the addon title holds shared New matches and Compact options for both Players and Groups. Compact reduces the filter panel size without shrinking result rows.

The addon filters results already returned by Blizzard. It does **not** automatically refresh searches or invite players. Quick Whisper sends only after you click an envelope with immediate sending enabled, or press Send in its review window. Area information does not indicate distance to the dungeon.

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
| Players / Groups | Switch listing type; retain separate filter choices |
| Left-click a class or role | Toggle inclusion |
| Right-click a class | Toggle exclusion, shown by a red X |
| Styles | Expand/collapse playstyle choices |
| Class icon after Needs | In Groups, exclude your character's class; active state has a red X |
| Display settings gear → New matches | Enable/disable NEW markers and new-first ordering for both modes |
| Activity star | Save all selected activities, or remove them if all are already favorites |
| Arrow beside the star | Check/uncheck to apply immediately; clear the last checkbox to search the whole category |
| Title +/- | Collapse/expand the card without disabling filters |
| Gear → Pause filters / Resume | Bypass/restore filters for the current mode, keeping selections |
| Gear → Start tour | Replay the eight-step introduction |
| Display settings gear → Compact | Shrink filter controls in both modes |
| Reset | Clear filters and collapse Styles in the current mode |

No selected classes means all classes; no selected roles means all roles. Choices within a filter use OR, while class, role and playstyle filters combine with AND. For example, Priest + Shaman together with Healer shows healers from either class.

**Players** shows individual player listings. **Groups** shows group listings;
its role row is labeled **Needs** and filters the `TANK_REMAINING`,
`HEALER_REMAINING` and `DAMAGER_REMAINING` values reported by Blizzard.
Select Healer to show groups with an open healer position, or Tank + Healer to
show groups with space for either role. No roles selected shows all groups,
including those with unknown slot data, unless another active filter excludes them. Unknown slot data cannot satisfy a
selected role; the addon never guesses availability from current composition.
**Exclude my class** is off by default. For example, a Rogue sees only groups whose complete member data contains no Rogue. This option also restricts role counters, is cleared by Reset in Groups and a fresh login, and survives `/reload`. With the option off, no member-class scans are performed.

Availability does not guarantee that the leader will accept a player.

Class/role/style selections and Styles expansion are remembered separately for
each mode. Reset affects the current mode, preserving the other mode's choices.
Compact and New matches are shared; NEW markers and the display settings gear are available in both modes. Settings survive
`/reload` within the session. A fresh login clears both modes and starts in Players.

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

## Quick Whisper

In **Players**, click the envelope to invite that individual player with a plain-text message. In **Groups**, use the envelope to ask to join the group leader's group. Both actions open a review by default. Press **Send** in the review to send it. Enable **Send whisper immediately** in the addon gear menu to send directly on envelope click; this option is off on a fresh login and survives a UI reload within the session. A short recipient cooldown blocks duplicate clicks. Unavailable, delisted or changed listings cannot send through a stale review.

The gear menu also contains **Edit whisper messages...**. The editor opens the current LFG mode: **Players — Invite players** or **Groups — Join a group**. Each has its own Simple/Friendly/Short suggestions, editable message and live preview. Players uses plain text without placeholders; Groups retains `{activity}` and `{role}`. Changing tabs retains both unsaved drafts. A common **Save** validates and saves both messages together, per character across logins. **Cancel** discards all unsaved edits. **Restore Players default / Restore Groups default** resets only the selected draft; Save is still needed. An Unsaved changes indicator and the tab descriptions make the scope clear. Existing custom Groups messages migrate unchanged. Saving or choosing a suggestion sends nothing.

In Groups messages, `{activity}` is the selected dungeon or area. Dungeon role lists use the selected **Needs** roles, such as `Tank / Healer`. Area suggestions omit dungeon roles. For a group advertising several activities, a single matching selected activity can identify the intended one; otherwise the envelope opens a review, even in immediate mode. Missing required placeholder data also opens a generic editable review. Messages must be single-line and fit the game's 255-byte limit.

The envelope turns green only after an outgoing confirmation matching an explicit Quick Whisper send. Confirmation also acknowledges NEW without moving the row. While the sent indicator is active, refreshing or replacing the result ID does not mark that recipient's listing NEW again. It remembers just the latest Quick Whisper to that recipient for **ten minutes**, across listing refreshes. Another confirmed Quick Whisper restarts that time. The tooltip shows the sent text and age; it is not a read receipt. Personal/manual whispers are not recorded or shown. The addon subscribes to outgoing whisper confirmations only while its own send attempts are pending, and never collects incoming messages. Pending attempts expire after five seconds, and all transient text is cleared on logout; sent history is never saved to disk. The template preference itself is saved.

Close the game before upgrading from 1.0.0: the TOC loads new Lua files and declares account-wide onboarding and per-character whisper/favorites settings.

## Commands

- `/arf` — show help and the installed version.
- `/arf reset` — clear filters.
- `/arf status` — show diagnostic counters and the last filtering error, if any.
- `/arf demo` — toggle a visual preview of friend, guild and recently grouped icons.
- `/arf demo on` / `/arf demo off` — explicitly enable or disable that preview.

`/flfg` remains available as an alias.

For the demo, select Players in LFG with individual player results, then enter `/arf demo`.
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

Current version: **1.1.0**.

Run the offline Lua 5.1 regression suite from the repository root:

```sh
lua5.1 tests/test.lua
```

The suite contains **590 checks** using a simulated WoW API and frame environment. These cover player/group filters and counters, independent mode state and layouts, Collapse/Pause persistence and bypass behavior, first-use tour dismissal/replay and layout restoration, per-character favorites persistence and validation, native dungeon/raid switching, unavailable activities and single-search behavior, changes to available group slots and member classes, incomplete class data, optional roster-scan costs, scroll retention, event bursts, NEW lifetimes and hover cancellation, refresh status, player area display, friend/guild badges, dungeon history, and demo isolation. Offline checks do not replace in-game validation.

You can optionally run against Blizzard's actual `LFGBrowseMixin:UpdateResultList` and `UpdateResults` functions by supplying a local UI source file:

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
# Example for the next release, after updating the version to 1.0.1:
git tag -a v1.0.1 -m "Azeroth RoleFinder 1.0.1"
git push origin v1.0.1
```

Tags with `-alpha` or `-beta` publish prereleases. CurseForge can still review
uploaded files before making them available. Check the Actions run and both
destinations before retrying a failed publish: uploads to the two services are
not atomic, so one destination may already have the release.

## License

No open-source license has been selected yet.

### Interface blocked-action diagnostics

After an interface action error, run `/arf status` before reloading. The report lists up to ten distinct `ADDON_ACTION_BLOCKED` / `ADDON_ACTION_FORBIDDEN` events, the native reported addon/function, occurrence count and current filter/layout state. Repeated events update the count without repeated notifications. Attribution is not proof of the original taint source. Records stay in memory and clear on reload; personal messages, listing names and history are not included. With the native profiler available, status also reports last/average/maximum filter execution time, including the native UI work invoked during filtering. This measures filtering work, not total game FPS. No new timers or global error-handler hooks are installed.
