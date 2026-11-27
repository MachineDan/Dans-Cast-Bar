<p align="center">
  <img src="media/dans-cast-bar-logo.webp" alt="Dan's Cast Bar logo" width="320">
</p>

# Dan's Cast Bar

Quartz-style extras for WoW Forever's own cast bar: see how long your whole crafting queue will take,
without changing the bar's look.

Dan's Cast Bar adds to the cast bar Blizzard already shows instead of replacing it. Its shape, size and
place stay exactly as you set them in Edit Mode. Every extra has its own checkbox, so keep the ones
you like and turn off the rest.

## Features

- **One bar for the whole crafting batch:** click **Create** for 5 items and the bar fills once over all
  five instead of five times. It shows the time left for the whole batch (`0:42 / 3:45`) and how many
  crafts are left, the current one included: `Linen Shirt (5)`, `(4)` ... `(1)`. It keeps going after a
  `/reload`.
- **Crafted item icon:** while crafting, the icon is the item you're making, not the profession's.
- **Cast time:** time left / total time above the bar.
- **Spell icon** on the left of the bar.
- **Target name:** `Fireball -> Hogger`.
- **Latency:** a red part at the end of the bar for your lag. Once the fill reaches it, you can already
  start your next cast.
- **Range colour:** the bar turns red while your target is out of range of the spell you're casting.
- **Channel ticks:** marks on the bar for each tick of Drain Life, Mind Flay, Blizzard, Arcane Missiles,
  Hellfire, Tranquility and other channelled spells.
- **Global cooldown spark:** a spark runs along the top of the bar during the global cooldown, also for
  instant spells.

## Installation

1. Download **`DansCastBar-x.y.z.zip`** from the [latest release](https://github.com/MachineDan/Dans-Cast-Bar/releases/latest)
   (not the "Source code" downloads, and not **Code → Download ZIP**).
2. Open the zip and drag the **`DansCastBar`** folder inside it into your AddOns folder, for example
   `World of Warcraft\_forever_\Interface\AddOns\`. You should end up with `AddOns\DansCastBar\DansCastBar.toc`.
3. Type `/reload` in game, or restart it.

Or install it through the CurseForge app, which does all of this for you.

## Usage

Cast or craft as usual. Open the options with `/dcb`, or from **Esc → Options → AddOns → Dan's Cast Bar**.
Changes apply from your next cast.

| Option | What it does |
| --- | --- |
| **Crafting: one bar for the whole batch** | Several crafts fill one bar, with the batch's time left and crafts left |
| **Cast time** | Time left / total above the bar (instead of Blizzard's cast time text) |
| **Spell icon** | The spell's icon left of the bar; the made item's icon when crafting |
| **Target name** | Who you're casting at, after the spell name |
| **Latency** | Red part at the end of the bar for your lag |
| **Range colour** | Red bar while your target is out of range |
| **Channel ticks** | A mark for each tick of channelled spells |
| **Global cooldown spark** | A spark along the top of the bar during the global cooldown |
| **Defaults** | Turn every option back on |

All options are on by default.

### Slash commands

| Command | What it does |
| --- | --- |
| `/dcb` | Open the options |
| `/dcb log` | Show the last crafting events in chat |
| `/dcb debug` | Print what the addon sees and save it (for bug reports) |

## Good to know

- **Works with Blizzard's crafting window and TradeSkillMaster**, for crafts started with **Create** or
  **Create All**. A single craft shows the normal bar.
- **Cast bar locked to the player frame:** the extras follow it there, and the timer moves below the bar
  because the spell name sits on top. While the professions window is open, the game shows its own
  crafting bar over the window; the batch timer works on that one too.
- **In combat** the game may hide your target's name and range from addons. Then the target name and the
  range colour simply don't show.
- **Other cast bar addons** that replace Blizzard's bar (Quartz and similar) hide the bar these extras are
  drawn on, so use one or the other.

## Compatibility

Made for the WoW Forever (**1.60**) client. No libraries.

Inspired by [Quartz](https://github.com/Nevcairiel/Quartz)'s modules.

## License

[MIT](LICENSE)
