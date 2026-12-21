# Sir Kicksalot JUICE mod

Game feel improvements, gameplay changes and a bunch of spells for The Adventures of Sir Kicksalot.

Two mods. No game files are changed.

## Install (Steam, Windows)

1. Download `sir-kicksalot-mods.zip` from the
   [latest release](https://github.com/SushinDev/sir-kicksalot-juice-mod/releases/latest).
2. In Steam, right-click the game and choose **Manage > Browse local files**.
3. Drag everything in the zip into that folder.

The zip holds `override.cfg` and a `mods` folder. If you already have an `override.cfg`
from another mod, add the two `[autoload]` lines to it instead of replacing it.

### Uninstalling

**Reset your skills first**, or the points spent on mod skills are not returned.

1. With the mods still installed, open the skill tree from the menu, outside a level.
2. Choose **Reset Skills** and confirm the screen. All your points are refunded.
3. Delete `override.cfg` and the `mods` folder.
4. Spend your points again in the unmodded game.

If you already uninstalled, reinstall, reset your skills, then uninstall again.
Skill book bonus points stay in your save. Normal skills you unlocked stay unlocked.
Saves are in `%APPDATA%\Godot\app_userdata\Sir Kicksalot\savegames`.

To run only one mod, remove the other's line from `override.cfg`.

**Back up your save first.** The mods write to it (mod skills and book bonuses).

## Gameplay mod (`juice`)

`J` turns the combat and enemy changes on and off. Double skill books stays on.

### Combat feel
- Weapon attacks 25% faster, kicks 30% faster
- Hit-stop, screen shake and extra blood on hits
- Slow-motion kills: always on the last enemy after you, sometimes otherwise
- Clashes: if you and an enemy swing weapons at each other at the same time (within 0.2 seconds), neither hit lands and you are both shoved apart. Blocking and parrying work as usual

### Enemies
- Half health
- Enemies that die while frozen burst into body parts instead of only ice shards
- Twice as many. Story and unique characters and tutorial levels are not doubled

### Skill points
- Skill books are worth 2 points, including books you already found

## Skills mod (`skills`)

New skills appear in the game's skill tree.

### Red (melee)
| Skill | Cost | Unlocked from | Effect |
|---|---|---|---|
| Stagger | 1 | start | Melee hits make enemies flinch. Three quick hits, a heavy blow or a kick knocks them down. Leads to Fencing |
| Charged Attack | 1 | start (leads to Strength) | Hold attack as long as you like. After half a second the blow does 35% extra damage. Power Attack takes precedence |
| Parry | 2 | Fencing | Block just before a blow lands to disarm the attacker and leave them open |
| Fly Kick | 2 | Low Kick | Kick in mid-air to launch yourself forward, once per jump |
| Roll Strike | 1 | start | Attacking right after a roll (or clicking during one) skips most of the windup for a very fast strike. Melee weapons only |
| Air Strike | 1 | start (leads to High Kick) | Melee weapon attacks made in the air do 20% more damage and swing 30% faster |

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
| Sleep | 3 | start (leads to Big Spells) | A spell (30 mana): an enemy falls asleep where they are for 10 seconds. Any damage wakes them. With Spell Trap it makes a sleep trap, with Big Spells it sleeps everyone near the impact, and with Infuse Weapons (hold block, press spell) your blows put enemies to sleep for 30 seconds |

### Astral Projection
- `X` leaves your body and returns. `E` / `Z` fly up and down
- Costs 10 mana to start and 4 per second. Your body stays vulnerable
- Cast your spells from the spirit, including Mind Control on faraway enemies
- Cast Telekinesis on a weapon to possess it, then attack or throw with it
- Cast Telekinesis on an enemy to hold them in front of you and throw them

## Changelog

- **Unreleased:** Charged Attack and Roll Strike need no prerequisite. Charged Attack leads to Strength, Air Strike to High Kick. Sleep leads to Big Spells. Roll Strike and Air Strike skills. Sleep needs no prerequisite and its bolt is twice as fast. Enemies that die frozen burst into body parts.
- **v1.0.1:** weapon clashes (gameplay mod) and the Sleep spell (skills mod). The skill tree is a little wider to fit Sleep.
- **v1.0.0:** first release.

## Changing the settings

The mod files are plain text, so you can tune them with Notepad.

1. Close the game.
2. In the game folder, open `mods`, then `juice` or `skills`.
3. Right-click a `.gd` file and choose **Open with > Notepad**.
4. Make a copy of the file first, so you can undo a mistake.
5. Change a number, save, and start the game.

Most settings are lines near the top that start with `const`. Change only what comes
after the `=`. For example, this line in `juice.gd` controls enemy health
(`0.5` is half, `1.0` is normal):

```
const ENEMY_HEALTH := 0.5         # share of their normal health
```

| File | Settings to try |
|---|---|
| `juice/juice.gd` | `ENEMY_HEALTH`, `DOUBLE_ENEMIES` (`true` or `false`), `WEAPON_SPEED`, `KICK_SPEED`, `SHAKE`, `CLASH_WINDOW`, `CLASH_SPEED` |
| `skills/skills.gd` | `BOIL_COST`, `SLOW_SCALE`, `WALL_PUSH`, `FLY_KICK_SPEED` |
| `skills/melee.gd` | `PARRY_WINDOW`, `CHARGE_BONUS`, `COMBO_HITS` |
| `skills/astral.gd` | `ASTRAL_DRAIN`, `TK_RANGE` |

A skill's cost is the first number in its `SkillData.new(...)` line in `skills.gd`.

If part of the mod stops working after an edit, put your copy back. Installing a new
release overwrites your changes.

## AI disclosure

The code and documentation for these mods were generated with Claude, Anthropic's AI,
based on my ideas and direction.

## License

[MIT](LICENSE). This covers the mod files only, not the game.
