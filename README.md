# Sir Kicksalot mods

Game feel improvements, gameplay changes and a bunch of spells for The Adventures of Sir Kicksalot.

Two mods. No game files are changed.

## Install (Steam, Windows)

1. Download `sir-kicksalot-mods.zip` from the
   [latest release](https://github.com/SushinDev/sir-kicksalot-juice-mod/releases/latest).
2. In Steam, right-click the game and choose **Manage > Browse local files**.
3. Drag everything in the zip into that folder.

The zip holds `override.cfg` and a `mods` folder. If you already have an `override.cfg`
from another mod, add the two `[autoload]` lines to it instead of replacing it.

To uninstall, delete `override.cfg` and the `mods` folder. To run only one mod, remove
the other's line from `override.cfg`.

**Back up your save first.** The mods write to it (mod skills and book bonuses).

## Gameplay mod (`juice`)

`J` turns the combat and enemy changes on and off. Double skill books stays on.

### Combat feel
- Weapon attacks 25% faster, kicks 30% faster
- Hit-stop, screen shake and extra blood on hits
- Slow-motion kills: always on the last enemy after you, sometimes otherwise

### Enemies
- Half health
- Twice as many. Story and unique characters and tutorial levels are not doubled

### Skill points
- Skill books are worth 2 points, including books you already found

## Skills mod (`skills`)

New skills appear in the game's skill tree.

### Red (melee)
| Skill | Cost | Unlocked from | Effect |
|---|---|---|---|
| Stagger | 1 | start | Melee hits make enemies flinch. Three quick hits, a heavy blow or a kick knocks them down. Leads to Fencing |
| Charged Attack | 1 | Healthy | Hold attack as long as you like. After half a second the blow does 35% extra damage. Power Attack takes precedence |
| Parry | 2 | Fencing | Block just before a blow lands to disarm the attacker and leave them open |
| Fly Kick | 2 | Low Kick | Kick in mid-air to launch yourself forward, once per jump |

**Finisher** (existing skill) now also executes downed or parried enemies on a melee hit.
Tough enemies lose a large chunk of health instead.

### Green (ranged and movement)
| Skill | Cost | Unlocked from | Effect |
|---|---|---|---|
| Slow Motion | 2 | start | Tap Left Alt to toggle 35% game speed. Leads to Focus |
| Focus | 2 | Headshot or Slow Motion | Draw your bow while crouching: slow time, zoom, less arrow drop, double headshot damage |
| Arrow Time | 2 | Double Jump | Draw your bow in mid-air to slow time to 15% |
| Silent Steps | 3 | Fast Sneak | Footsteps make no sound |
| Wall Jump | 2 | Backstab | Jump again in mid-air next to a wall, pushing away from it (not while facing the wall). Leads to Grappling Hook |

### Blue (magic)
| Skill | Cost | Unlocked from | Effect |
|---|---|---|---|
| Astral Projection | 4 | Illusion | See below. Leads to Mind Control |
| Blood Boil | 4 | Big Spells | A spell (80 mana): an enemy bursts apart and nearby enemies catch fire. Tough enemies survive with 40% less health |
| Glass Cannon | 4 | More Mana | -50% life, +50% mana and mana regeneration |

### Astral Projection
- `X` leaves your body and returns. `E` / `Z` fly up and down
- Costs 10 mana to start and 4 per second. Your body stays vulnerable
- Cast your spells from the spirit, including Mind Control on faraway enemies
- Cast Telekinesis on a weapon to possess it, then attack or throw with it
- Cast Telekinesis on an enemy to hold them in front of you and throw them

## AI disclosure

The code and documentation for these mods were generated with Claude, Anthropic's AI,
based on my ideas and direction.
