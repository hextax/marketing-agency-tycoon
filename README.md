# Marketing Agency Tycoon (Roblox)

Start in a garage with one intern. Run ad campaigns for clients, hire staff, unlock bigger
ad channels, move into better offices and rebirth for permanent boosts.

## Quick start (no tools needed)

1. Open **`MarketingAgencyTycoon.rbxlx`** in Roblox Studio (File > Open from File).
2. Press **Play**. The world, plots and UI are all built by the scripts.

## Working with Rojo (recommended for further development)

The source of truth is `src/`. To sync code live into Studio:

```bash
rojo serve
```

Then click **Connect** in the Rojo Studio plugin. To rebuild the place file:

```bash
rojo build default.project.json -o MarketingAgencyTycoon.rbxlx
```

## Before publishing

- **Saving:** Game Settings > Security > enable *Studio Access to API Services* (for testing
  saves in Studio). Live servers save automatically.
- **Max Players:** set to **6** (Game Settings > Places). There are 6 agency plots.
- **2x Cash game pass:** create it on the Creator Dashboard, then put its ID in
  `src/shared/Config.luau` > `Config.GamePasses.DoubleCash`.

## How it plays

| System | What it does |
| --- | --- |
| Clients | Launch campaigns; they pay cash + reputation after a timer. Higher reputation unlocks bigger clients. |
| Channels | Flyers > Social > Radio > Billboards > TV > Viral. Multiply campaign pay and reputation, but take longer. |
| Staff | 6 roles that earn passive income. Each one shows up as a desk on your plot. |
| Office | 5 tiers. More campaign slots at once, an income multiplier, and taller walls on your plot. |
| Rebirth | At $1B, reset for +50% earnings forever. |
| Daily reward | Every 20 hours, worth about 3 minutes of passive income. |
| Global leaderboard | "Top Agencies": lifetime earnings across all servers (rebirths don't reset it). Shown on a board near the map center and in a menu tab that highlights your own rank. Refreshes every minute. |
| Sounds & popups | Purchase, error, campaign-finished, reward, event and rebirth sounds (with an on/off button). Cash counts up smoothly, "+$X" floats above your character on rewards, and passive income ticks under the cash counter. |
| Random events | Every 3-6 minutes: Gone Viral (3x campaign pay), Rush Hour (2x faster campaigns), Influencer Shoutout (2x staff income), Mystery Client (grab a golden briefcase on your plot) or Ad Award (instant reputation). In Studio they fire every 25 seconds so you can test them. |

All numbers live in `src/shared/Config.luau`. In a simulation, a player who buys everything
as soon as they can afford it reaches the first rebirth in about 47 minutes (with events) and sees every
client along the way. Expect real players to take 1-2 hours.

## Files

```
src/shared/Config.luau      balance: staff, channels, clients, offices, rebirth
src/shared/Economy.luau     formulas shared by client and server
src/shared/Format.luau      $1.25M style number formatting
src/server/Main.server.luau sessions, remotes, purchase validation, income loop
src/server/DataService.luau DataStore load/save (never overwrites saves after a failed load)
src/server/PlotService.luau builds the map, plots, walls, desks and event briefcases
src/server/LeaderboardService.luau global lifetime-earnings leaderboard
src/client/UI.client.luau   HUD, shop tabs, campaign tracker, toasts
```

## Ideas for next steps

- Replace placeholder parts with real office models and staff NPCs
- Session locking for saves (e.g. ProfileStore) before a big launch
- Replace the placeholder sounds (see `Config.Sounds`) with Creator Store audio
- A tutorial arrow for new players
