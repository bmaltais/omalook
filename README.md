# omalook

Switch the whole desktop look of [Omarchy](https://omarchy.org) in one step:

```bash
omalook set windows        # the Windows 11 look (omadows)
omalook set macos          # the macOS look (omatosh)
omalook set neumorphism    # the soft-UI look (omaneu): pale surfaces, big rounding, soft shadows
omalook set stock          # back to the theme you had, every extra off
```

Words: an Omarchy **theme** is colours and wallpapers. A **look** (`windows`, `macos`, `neumorphism`, or `stock` for none) is the shape,
keys and behaviour of the desktop on top of a theme. A **dressed theme** is an Omarchy theme rendered for a look
(`windows-<theme>`, made by the look's own `dress` command). Omarchy's own picker already lists every installed theme,
and `omarchy theme set` switches one. omalook is not a second picker. It adds what a *look* needs on top of a theme:
the bundle of opt-in extras (floating windows, a taskbar, an
Alt+Tab switcher, a settings panel, the GTK theme and icons inside apps) turned on with the look and turned off, with
your earlier values put back, when you leave it. It is one bash script plus `jq` and `git`. No daemon, no root.

## Commands

| Command | What it does |
| --- | --- |
| `omalook list` | The known looks: installed or not, their themes and where they come from. |
| `omalook status [--json]` | The look omalook switched to, your earlier theme, the active theme (for a dressed theme: the look and the theme it was made from), and each installed look's extras (on/off). `--json` prints one JSON object instead (`look`, `switched`, `previousTheme`, `activeTheme`, `activeThemeInfo`, and `looks`: per look its `title`, `label` and `tagline` (plain words for a panel, from the manifest's optional `label` and `tagline`; they fall back to `title` and `""`, and exist for a look that is not installed too), `installState`, `dress` and `accent` (whether the look can dress themes and set an accent), `themes` (its own dark and light theme), `layout` (the manifest's optional `layout` word, or `null`) and `preview` (the absolute path of the look's own screenshot, below, or `null`: no `preview` key, the look not installed, or no regular file there), `ownThemes` (`{dark, light}`, each `{name, palette}` read from the installed theme's `colors.toml`, or `null` when the look is not installed; `palette` is `{background, surface, foreground, accent, colors: [red, yellow, green, cyan, blue, magenta]}`, a missing key `null`, the whole palette `null` with no readable file), `source` (`git` and `commit`, or `path`) and `extras` with `state`, `ours`, `managed` (omalook turned it on, or the look holds a record of it: `extras off` may turn it off), `description`, `default`, `label` and `summary` (plain words, from the extra's optional `label` and `summary`; they fall back to its name and `description`); the extras of a look that is not installed read `off`), for a panel or a script. Any other argument is an error. |
| `omalook set LOOK [--mode dark\|light] [--extras a,b\|all\|none] [--yes]` | Switch to a look (below). |
| `omalook set stock` | Restore your earlier theme (from a dressed theme: the theme it was made from) and turn off every extra omalook turned on. No theme file is deleted. |
| `omalook install LOOK` | Install a look's theme files only: no extras, no theme switch. |
| `omalook remove LOOK [--yes]` | Uninstall a look completely (through `stock` first when it is the current one). Its remembered tweaks go with it. |
| `omalook extras on\|off NAME...` | Turn extras of the current look on or off, one by one (below). |
| `omalook panel install\|remove\|open\|status` | The settings panel for the Omarchy shell (below). |
| `omalook memory [LOOK\|stock]` | The StartBar tweaks remembered for each look (below). |
| `omalook forget LOOK\|stock\|all` | Drop them. |
| `omalook dress THEME [--light\|--dark] [--accent X]`, `omalook dress --install URL [--no-switch]`, `--list`, `--remove THEME`, `--refresh-modules` | Dress an Omarchy theme in the current look, or install a theme and dress it (below). |
| `omalook accent COLOR\|--from-wallpaper\|--reset\|--status` | The look's accent colour (below). |
| `omalook add PATH\|GIT-URL [--commit SHA]` | Register a look from its `omalook.json`. |
| `omalook validate PATH\|FILE` | Check a look's `omalook.json`: problems (exit 1), and warnings (an unknown `layout`, a `preview` that is not a safe path) that leave it valid. |

Put `omalook` on your `PATH` with `./install.sh` (a symlink `~/.local/bin/omalook` to this folder's script; it refuses a
file or link of that name that is not its own, and `./install.sh --uninstall` removes the link). `windows`, `macos` and `neumorphism` are
known out of the box (`looks/`); `omalook add` registers more.

## What `set` does

1. The look must be known; otherwise the known looks are listed and the exit status is 1.
2. **Installed?** Its theme folders exist and carry the look's marker file (`.omadows`, `.omatosh`, `.omaneu`). A folder of a
   theme's name that is *not* the look's is somebody's own: omalook refuses, even with `--yes`.
3. **Not installed: it asks first.** Nothing is installed silently:

   ```
   windows is not installed (source: https://github.com/bmaltais/omadows @ 0290713487ea). Install it, with floating taskbar topbar appearance? [y/N]
   ```

   Only `y` installs. `--yes` skips the question. With no terminal and no `--yes`, nothing is changed, the exit status
   is 2 and the exact command to run is printed (`omalook set windows --yes`). Installing is running the look's
   own `install.sh --files-only`, the same installer you would run by hand; omalook has no install logic of its own.
   A look from a git URL is cloned to `~/.local/share/omalook/looks/NAME` at its pinned commit, and the commit is
   checked after checkout. If the clone fails (offline, or a look that lives in a private repo you are not signed in for: `gh auth login &&
   gh auth setup-git`) nothing is changed and it says so.
4. **Your earlier theme is recorded once**, at the first switch (`~/.local/state/omalook/state.json`), and announced:
   `your earlier theme: retro-82 (…)`. A second switch never records a look's own theme as the original. When the
   active theme at the first switch is itself a look's (you installed Omadows before omalook existed), it is not your
   theme: omalook asks that look for the theme it recorded at its install (`extras previous-theme`), and follows the
   chain (omadows → glassy → retro-82) until a theme that no look owns. A look owns the theme names in its manifest and
   every *dressed theme* of it (below); when the active theme is a dressed theme whose source theme is still installed,
   the source is your earlier theme. A loop, or a look that records nothing, ends in
   Omarchy's default theme (`omarchy-theme-default`), and the output says so.
5. **Extras:** every extra omalook turned on for another look (or that this look no longer wants) goes off; the look's
   extras go on (the manifest's defaults, or `--extras`). Each extra records and restores its own earlier values (the
   workspace layout, StartBar's keys, your GTK theme). Who turned an extra on decides whose it is:
   - **on, and the look holds a record of your earlier value** (`NAME on ours`: Omadows' `previous-layout`, `taskbar.json`,
     `appearance/` and hook, the plugin folder with the look's marker): the look's, even when its own installer did it
     before omalook existed. omalook manages it: `set` of another look and `stock` turn it off, and the earlier value
     comes back.
   - **on, with no such record** (`NAME on`: your own floating layout): yours. It is left alone, and `stock` does not
     turn it off.

   One that fails to turn on is reported and the rest go on.
6. **Your tweaks** of StartBar's settings are saved before the old look's extras go off and put back after the new look's
   extras are on (below).
7. `omarchy theme set` with the look's dark or light theme: `--mode`, else the mode of the current theme.

`stock` turns the extras it manages off first, then sets your earlier theme and says which and why
(`switching back to retro-82 (…)`), then forgets the state. If setting the theme fails the state stays, so
`omalook set stock` can be run again. With no state at all (an older omalook forgot it) but a look's theme active,
`stock` works the earlier theme out the same way. A second `stock` finds nothing to do.

## Dressed themes

A look can write a *dressed theme*: a user theme folder in `~/.config/omarchy/themes` (for the Windows look,
`windows-<theme>`, rendered from one of your Omarchy themes) that holds the look's marker file and a `.dressed` JSON file
`{"look": "windows", "source": "frost", "mode": "dark", ...}`. The look makes them (see [Dress and accent](#dress-and-accent)
for how omalook asks it to); omalook recognises them:

- A theme belongs to a look when it is in the look's manifest `themes`, **or** its folder has the look's marker and a
  `.dressed` whose `look` is the look's name. A folder with only one of the two, or with the `.dressed` of another look, is
  not claimed. So `omalook status` and the switch logic know that `windows-frost` is the Windows look.
- `omalook status` names it: `active theme: windows-frost (dressed theme of the windows look, made from frost)`.
- `omalook set stock` from a dressed theme goes back to its source theme (`frost`), even when the first switch recorded
  another earlier theme. When the source is no longer installed it falls back as for any look's theme: the look's own
  record, else Omarchy's default theme. A first switch from a dressed theme records its source as your earlier theme.
- `omalook set OTHER-LOOK` from a dressed theme goes to the other look's own theme, as from any look's theme.

## Dress and accent

A look that can dress themes says so in its manifest (`dress`, below), and then any Omarchy theme can be dressed in it, and
its accent set, from omalook:

```bash
omalook dress frost                          # frost dressed in the current look (Windows: windows-frost)
omalook dress frost --light --accent '#e81123'
omalook dress --install https://github.com/erikrjohansson/omarchy-sleighride-theme   # install, dress, switch
omalook dress --install URL --no-switch      # install and dress, print the command to switch
omalook dress --list                         # the dressed themes
omalook dress --list --json                  # the same as JSON, for a panel (the look's own flag; omalook adds preview and palette)
omalook dress --available --json             # the themes that could be dressed, as JSON (preview, palette, dressedAs, active added)
omalook dress frost --use                    # dress frost (or keep a fresh copy), then `omarchy theme set` it: one command, one status
omalook dress --remove frost
omalook dress --refresh-modules
omalook accent '#e81123'                     # also --from-wallpaper [FILE], --reset, --status
omalook accent --status --json               # the look's accent state as JSON (also passed through)
omalook dress frost --look windows           # a look by name, whatever the current one is
```

omalook does not know what dressing is. It runs the look's own `dress` (or `accent`) command in the look's source folder
(fetched at its pin first, like extras) and passes every other argument through, one for one, with no shell in between
(spaces, quotes and `$` arrive as typed), so the look's own `--help` and option checks apply (`omalook dress --help` is the
look's). `--look NAME` is omalook's: it picks the look (default: the current look; with the current look `stock` it is
required) and is not passed on. The command's exit status is omalook's. When the look has no `dress` key, omalook says so
and runs nothing: the macOS look cannot dress themes until omatosh gets its own `./dress`. When the look's pin
predates its `dress` command, omalook says that too; bump the pin (`scripts/pin`).

Three cases are omalook's own, for the settings panel; the look's other output is passed through as it is:

- `dress --list --json` and `dress --available --json` (when the look prints a JSON array of records with a `name`) come back
  with `preview` and `palette` added to each record. `preview` is the real path of a regular, not linked, `preview.png`,
  `preview.jpg` or `preview.webp` in the theme's folder (`~/.config/omarchy/themes/NAME`, for `--available` then
  `$OMARCHY_PATH/themes/NAME`, then `/usr/share/omarchy/themes/NAME`), or `null`; for `--list` a dressed folder whose picture
  is only a link falls back to its source theme's. `palette` is read from that folder's `colors.toml` (as in `status --json`),
  or `null`. `--available` records also get `dressedAs` (the dressed theme made from it, from the look's own `--list`, when
  `dressed` is true, else `null`) and `active` (the active theme is the record's name or its `dressedAs`). Any other output,
  an array without names, or a failure leaves the look's output exactly as it was; the exit status is the look's.
- `dress THEME --use [--light|--dark] [--accent COLOUR]` dresses THEME, then runs `omarchy theme set` on the dressed theme the
  look's `dress --list --json` names (the record whose `source` is THEME). With no flag and a dressed copy whose
  `sourceUpdated` is false, the dressing is skipped. One command, one status: each failing step is named on stderr, and
  nothing is switched when the dressing fails.

## Extras, one at a time

`omalook set` turns the extras of a look on together. `omalook extras on|off NAME...` changes some of them afterwards, in the
current look (not `stock`, which has none; the look must be installed), by the same rules as `set`:

- An extra omalook turns on is recorded as managed, so leaving the look turns it off and puts your earlier value back.
  `extras off` turns off an extra that is managed (or that the look holds a record for: `NAME on ours`).
- An extra that is on with no such record is **yours**: `extras on` leaves it alone and `extras off` refuses (exit 1) and
  changes nothing. Turning off something omalook did not turn on could lose your setup.
- An unknown name is refused before anything runs. One that fails to turn on is reported, exits 1 and is not recorded.
- Your StartBar tweaks of the extra's keys are saved before and put back after (`omalook: windows: your tweaks are back: ...`),
  so turning the taskbar off and on again keeps your icon alignment. They are kept for a key whose extra is off meanwhile.

## Panel

`omalook panel install` puts a settings panel (titled *Appearance*) on the Omarchy bar, for the days you would rather not type: a
shell plugin (`plugin/`, id `io.github.bmaltais.omalook-panel`), a 520 px card with the Omarchy theme, spacing tokens and
motion, keyboard friendly (Tab and Shift+Tab, arrows, Enter or Space, Escape). The main page has four parts, in this order:
**Look**, **Colours**, **Accent colour** and **Extras**; *All themes* and *Extras* open a page each. It has no logic of its own: it reads
`omalook status --json`, `omalook dress --list --json`, `omalook dress --available --json` and `omalook accent --status --json`,
and everything it does is one omalook command run as an argument list, never through a shell (a theme name or a URL that was
typed cannot become a command). After each command it reads the JSON again. One command runs at a time: the page dims and its
controls are off meanwhile.

An action keeps running when the shell reloads its plugins, which switching a look often causes (the look installs its own
panel extra, and the shell rebuilds every panel): the panel runs actions through `plugin/run-detached`, a small script that
starts the command in a session of its own and keeps its output and exit status under `$XDG_RUNTIME_DIR/omalook-panel/`
(mode 0700, one job at a time, only the command line and what it printed). A panel that opens after a reload finds the job,
shows it running, and reports its result once; a job that stopped without an exit status shows *Interrupted*, and one that runs
for more than 30 minutes is killed and shown as *Timed out* (`OMALOOK_JOB_TIMEOUT` changes the limit). Reads stay
ordinary child processes.

The card is a header (icon, *Appearance*, "Windows 11 · Frost": the look and the colours in use, and a refresh button), a page,
and a footer. The page is a `PageStack`: the main page, with room for drill-in pages one level deep (they slide in 24 px and
fade over 160 ms, through the shell's motion setting). Escape closes what was opened last: the question, then a drill-in page,
then the card.

1. **Look**: one picture card for each look the status lists, however many (nothing in the panel names a look), then
   Omarchy's own. Each card is a small desktop (`MiniDesktop`) with the look's name and tagline from the JSON ("Omarchy"
   for stock). What it draws comes from the manifest's `layout`: `taskbar-bottom` (a full-width taskbar flush with the bottom
   edge), `menubar-dock` (a menu bar and a dock pill) or `tiled` (a thin bar and tiled windows; Omarchy's own card is this
   one); a look with no `layout`, or one the panel does not know, gets a plain neutral card (its wallpaper and one window, no
   bar). It is painted from the look's own dark colours in `ownThemes`, or fallback colours while it is not installed. When
   the look has a `preview` that loads, that screenshot is the picture (cropped to fill) and the drawing shows only while it
   loads or if it fails; the panel loads only an absolute png, jpg or webp path with no `..`, as omalook gave it.
   The cards are three to a row, all one size; with one look the row is that look and Omarchy (two cards, not stretched),
   with more they wrap into rows of three and the page scrolls when it is too tall for the card. A name that does not fit
   is cut with `…` and a tagline is cut after two lines; the whole text is in the tooltip. A look that does not say whether
   it is installed is taken as not installed. The look in use has a 2 px accent ring and a check. A click or
   Enter opens an inline question under the cards (no window; Escape cancels): *Switch to macOS?*, what changes and how long
   it takes; a look that is not installed also says where it would be downloaded from and at which commit, and to continue
   only if you trust it. The filled button runs `omalook set LOOK` (`--yes` added for a look that is not installed, the
   question having been the confirmation) or `omalook set stock`. The look cards are one Tab stop: the arrows (or h, j, k
   and l) move among them in reading order (Left and Right run on across the rows, Up and Down move a row, and Down from a
   column the last row lacks goes to the last card), Home and End go to the first and the last, Enter or Space press, and the
   page scrolls to keep the card in view. When a command ends the keyboard goes back to what was pressed.
   With no look in use ("stock") the page is the same, with the Omarchy card marked; the sections
   below the cards (colours, accent, extras) are not shown, as stock has no extras and nothing to dress, and the line under the
   cards says that Omarchy's own style is what you have now. Pressing the card already in use does nothing.
2. **Colours** (a look that is installed; not for stock): a grid of at most six picture tiles, three to a row: the look's own
   Dark and Light (drawn from their `palette`, named "Windows 11 Dark"), then the theme in use, then the best of the others
   (dressed ones first, then yours that are new, then the rest), and *All themes (N) ›* under it, which opens the Themes page. A look
   that cannot dress themes shows only its own two tiles. A tile is a theme's `preview` picture, cropped to fill, when omalook
   gave a path that loads and sits under `~/.config/omarchy/themes` or `$OMARCHY_PATH/themes` (a picture anywhere else is not
   loaded); else its palette (background, the accent as a larger dot, the six colours); else a plain tile. The palette also
   stays under a picture that fails to load. The theme in use has the 2 px accent ring and a check. Badges at the top right: NEW
   (yours, not styled for the look yet: *Use* styles it first), ↻ (the original changed), `!` (broken wallpaper links, the look's
   files out of date, or the original is gone); a theme that cannot be styled is dimmed and its tooltip says why. A dressed theme
   that is not in use has a ⋯ menu (hover, the Menu key or Shift+F10, or a right click): *Use*, *Refresh from the original*
   (`omalook dress SOURCE`) and *Remove…* (an inline question: "Remove the Windows 11 copy of Nord? The original stays installed.";
   `omalook dress --remove`). A click, or Enter or Space, uses the theme: a dressed theme runs `omarchy theme set NAME`, one that is
   not dressed yet runs `omalook dress SOURCE --use` (dress, then set, in one busy state). The tiles are one Tab stop with the same
   keys as the look cards. One tile per source theme comes from `dress --available --json` (joined with `dress --list --json` for
   what is wrong with each copy), plus a dressed theme whose original is gone.
3. **Themes page** (*All themes*; Escape or ‹ goes back): *Themes for Windows 11* and *Find more ↗* (omarchy.org/themes in your
   browser), a filter (name or folder), a bar that is there only when it has something to say, *N new themes* with *Get them ready*
   (`omalook dress --all`) and *N changed* with *Refresh* (`omalook dress --refresh-stale`), *Your themes* and *Omarchy themes*
   as grids of the same tiles, and *Add from a link* (`omalook dress --install URL`, checked before it runs). A third bar line,
   *N themes have out-of-date look files* with *Update*, shows only when a styled theme's look files (its bar and window
   settings) are older than the look's: `omalook dress --refresh-modules`, which brings those of every styled theme up to
   date (it takes no theme, so the tile's menu row says "Update look files (all themes)"). The tile of such a theme says so in its
   tip, and its ⋯ menu offers that update in place of *Refresh from the original*, which would do nothing while the original is as it was.
4. **Accent colour** (a look that dresses themes and has an accent command; not for stock): one row of chips, a 24 px swatch in a 32 px
   hit area. *Theme's colour* (T) runs `omalook accent --reset` (each theme keeps its own accent), *From the wallpaper* runs
   `omalook accent --from-wallpaper` (also on the one in use: the picture may be another), then eight presets (the Windows accent
   grid: blue `#0078D4`, purple, pink, red, orange, yellow, green, graphite; a panel constant) run `omalook accent #rrggbb`, and
   *Custom…* opens a field. What is in use (`accent --status --json`: `mode` and `base`) has the 2 px accent ring and a check, and
   the line under the row names it ("From the wallpaper (#eeaf6e)", "Blue", "Your colour #12abcd"). A typed colour is checked
   (`#rrggbb`, the `#` optional, any case) before anything runs: anything else shows "Type a colour like #e81123." and runs nothing.
   One warning line, "Hard to read on Windows 11 Light and Nord", shows only when a theme's `accentContrast` is below 4.5. The chips
   are one Tab stop with the arrows (or h and l); Enter or Space choose; Escape closes the Custom field.
5. **Extras**: one row under the accent ("Extras", and what is on: "Floating windows, Taskbar and 1 more"; "All off" when none is),
   shown for a look that is installed and has extras. It opens the **Extras page** (‹ or Escape goes back): one switch for each
   extra of the look, with the label and the one-line summary that the look's `omalook.json` gives (`label` and `summary` in
   `status --json`), hairlines between and no boxes. A switch runs `omalook extras on NAME` or `omalook extras off NAME`, one command at
   a time (the page dims, the row pressed shows a spinner, the footer says "Turning on Taskbar…" and then "Taskbar is on", or
   "Couldn't turn on Taskbar" with *Details*), and the JSON is read again. An extra you set up yourself (on, not turned on by
   omalook) is shown on and cannot be changed: "You set this up yourself, so it stays as it is." The rows are one Tab stop: the
   Up and Down arrows (or k and j), Home and End move, Enter or Space press, and the keyboard goes back to the row after a command.
6. **Footer**: idle it is empty, or says "Windows 11 is in use" for four seconds after a switch; while a command runs it is a
   spinner and what runs ("Switching to macOS…"); a failure ("Couldn't switch to macOS") takes the urgent colour and stays until
   the next command. *Details* opens the exit status and the tail of the command's output.
7. **States**: grey blocks while the first read is pending; when the first read fails the page is replaced by *Can't reach
   omalook* with *Try again* and *Details*.

```bash
omalook panel install      # copy plugin/ to ~/.config/omarchy/plugins/ and put its icon on the bar (omarchy bar put)
omalook panel open         # the same as the icon: omarchy-shell shell toggle io.github.bmaltais.omalook-panel
omalook panel status       # installed, up to date with this checkout, enabled
omalook panel remove       # turn it off and delete that folder; nothing else is touched
```

`omarchy bar put` is all the enabling there is: for a bar widget the shell counts "enabled" as "on the bar" (it puts the entry in the bar layout, and leaves one that is there where it is), so `install` does not also run `omarchy plugin enable`. `remove` runs `omarchy plugin disable`, which takes it off the bar.

The panel is installed as a **copy** with a marker file (`.omalook`), not a link: it keeps working when this checkout moves or
is deleted, and the marker is how `install`, `remove` and `status` tell their own folder from somebody else's of the same name,
which they refuse and leave alone (a link of that name too). Run `install` again after updating omalook: that is the update.
The panel runs `omalook` by name and adds `~/.local/bin` to its path, so `./install.sh` (which links it there) is enough.
Bind a key in Hyprland to `omalook panel open` to open it from the keyboard.

## Your tweaks are remembered per look

A tweak you make in one look stays in that look: move the taskbar icons to the left in the Windows look, to the right in
the macOS look, and to the top in stock, and `omalook set windows`, `macos` and `stock` each bring back their own.

**What counts.** The StartBar keys that a look's extras set (the taskbar preset of omadows: `alignment`, `position`,
`autoHide`, `showClock`, `groupWindows`, `snapLayouts`, `startHoverOpen`, `opacity` and the keys of StartBar's newer
features). Each look names them with `extras keys [NAME...]` (below). Everything else in StartBar's entry of
`~/.config/omarchy/shell.json` (pins, icon size, recent apps, other plugins' entries) is **global**: the same in every
look, never saved, never touched.

**What happens at `omalook set TARGET`**, from the look you are in (stock is the look you are in when omalook has switched
nothing):

1. *Before leaving*, the current values of those keys (and whether each is present) are saved for the look you are in, to
   `~/.local/state/omalook/looks/LOOK.json`. A key that its extras do not set on this machine (an older StartBar lacks the
   feature), or whose extra is not on, is not saved.
2. The look is left as before: its extras go off and your earlier values come back.
3. TARGET is entered as before: its extras go on (the preset is written).
4. *After entering*, what was saved for TARGET goes over it, for the keys TARGET's extras set now and of the type the key
   has (`omalook: windows: your tweaks are back: alignment=right`). A corrupt file, a key unknown to the look or of another
   type, and a StartBar entry that is missing are ignored with a message; nothing is fatal.

**First visit.** No snapshot yet: the Windows look gets its plain preset; macOS and stock get the baseline, the StartBar
as it was when omalook first left a look (once Windows had put your values back), so a tweak made in one look does not
show up in a look you have never been in. `omalook memory` lists what is saved; `omalook forget windows` (or `macos`,
`stock`, `all`) drops it. Forgetting the look you are in changes nothing until you leave it, because leaving saves again:
switch away, forget, switch back.

**Set to the same look** saves and puts back the same values: your tweaks stay. A switch that fails half way (the theme
cannot be set) does not save twice: the retry keeps the first snapshot.

**Leaving for good.** `omalook remove LOOK` forgets that look's tweaks (reinstalling starts from the plain preset);
`omalook set stock` forgets nothing, stock is a look like the others. Uninstalling a look by hand with its own
`uninstall.sh` leaves its snapshot (`omalook forget LOOK`).

**Limits.**
- Only StartBar's entry and only the keys the looks declare. The look's own values that the extras record (the workspace
  layout, GTK theme, ...) are not tweaks and keep their own undo.
- The wallpaper is not omalook's: Omarchy remembers it per theme (`~/.local/state/omarchy/theme-backgrounds`), and each look
  has its own themes. The accent is per theme as well (omadows `./accent` keeps its record).
- A key that StartBar does not support on this machine is neither saved nor put back; its old value waits.
- Switching by hand (`omarchy theme set`, the look's own `install.sh` or `extras`) is not seen: omalook saves what is in
  StartBar when it next leaves the look it believes you are in.
- omadows used to keep this for the Windows look alone (`taskbar-memory.json`); omalook imports that file once as the
  Windows look's tweaks and deletes it.

## A look: `omalook.json`

JSON, because `jq` is already needed and bash cannot read TOML. It ships in the look's repo (omadows, omatosh and omaneu have
one) and is registered by `omalook add`.

```json
{
  "schemaVersion": 1,
  "name": "windows",                       // what you type; lowercase, not "stock"
  "title": "Windows 11 look (omadows)",
  "label": "Windows 11",                   // optional, for a panel: the look's plain name
  "tagline": "Taskbar at the bottom, Start menu, snapping",   // optional, one line for a panel
  "layout": "taskbar-bottom",              // optional, for a panel: how its card is drawn (below)
  "preview": "docs/preview.png",           // optional, for a panel: a screenshot inside the look's folder (below)
  "marker": ".omadows",                    // the file every installed theme folder of the look carries
  "themes": {"dark": "omadows", "light": "omadows-light"},
  "source": {"git": "https://github.com/bmaltais/omadows"},
  "install": ["./install.sh", "--files-only"],   // theme folders and plugins, no extras
  "uninstall": ["./uninstall.sh"],
  "previousState": "extras",               // each extra records and restores its own earlier values
  "dress": {                               // optional: the look can dress themes (omalook dress, omalook accent)
    "command": ["./dress"],
    "accentCommand": ["./accent"]          // optional
  },
  "extras": {
    "command": ["./extras"],               // extras on|off NAME..., status, previous-theme (below)
    "available": [{"name": "floating", "description": "…", "default": true,
                   "label": "Floating windows", "summary": "One plain sentence"}]   // label and summary are optional, for a panel
  }
}
```

(The comments above are explanation; the file is plain JSON.) The commands are relative to the repo, run from its
folder; `dress.command` and `dress.accentCommand` are checked like `extras.command` (a `./path` and fixed arguments). The extras command answers three things beyond `on` and `off NAME...`:

- `status`: one line per extra, `NAME off`, `NAME on ours` (on, and the look holds a record of your earlier value) or
  `NAME on` (on, with no such record: not the look's). A look that never says `ours` has every extra that is on
  counted as yours.
- `keys [NAME...]`: the StartBar keys the named extras (all, with no name) set on this machine, as one JSON object
  `{KEY: value}` (`{}` when they set none; a look that has no such command is taken as setting none). omalook uses the key
  names and the value types to remember your tweaks per look (above), and a look needs nothing else to take part. Which
  keys depends on the machine (a StartBar that lacks a feature does not set its key).
- `previous-theme`: the one theme the look's installer recorded as the one to go back to (nothing if none). Used to
  find your own theme when a look's theme is active at the first switch. A look is code that runs as you: add only sources you trust. The prompt shows the source and commit first.

**`layout` and `preview`** (both optional, for a panel; omalook itself does not use them). `layout` is how the panel draws
the look's card: `taskbar-bottom`, `menubar-dock` or `tiled`. Any other word is a warning from `omalook validate` (the panel
draws a plain card for it), and a value that is not text is an error; leave it out and the card is plain too. `preview` is a
path inside the look's own folder to a real screenshot, `png`, `jpg` or `webp`: relative, with no `..` and no `.` part, so it
cannot name a file outside the folder (a bad value, such as `preview@2x.png`, `../x.png` or an object, is a warning from `omalook validate` and the look has no picture: it never makes `status --json` fail for the other looks). `status --json` gives its absolute path only when the look
is installed and the file is a regular file reached through no link at all, in the folder or in the path (a link is
never followed); otherwise `null`. The two keys sit in the manifest, so they are part of what the pin checks.

The **commit pin is not in the manifest** (a commit cannot name itself). It lives in the entry omalook keeps: built-ins in
`looks/NAME.json` (made by `scripts/pin NAME REPO`), your own in `~/.local/share/omalook/registry/NAME.json` (made by
`omalook add GIT-URL`, which pins the commit it cloned). An entry is the manifest plus `source.commit`, so omalook
knows the theme names and extras without fetching; after checkout it refuses a repo whose `omalook.json` differs from
the registered one. `omalook add PATH` registers a folder instead and reads its manifest live: for a look under
development, with no clone and no pin.

**Keeping the built-in pins current.** A pin does not follow its repo: a fresh install gets the pinned commit, not main. So
after every merge in a look repo (omadows, omatosh), run `scripts/pin NAME REPO-DIR` and merge the bump here. `scripts/check-pins`
(part of `scripts/check`) reminds you: for a look repo on this machine it fetches `origin main` (read-only, 15 s limit) and
prints `warn: omadows main is N commits ahead of its pin (aaaaaaa..bbbbbbb): run scripts/pin windows ~/github/omadows`; a pin
that main's history does not hold (rewritten or diverged) is a warning too. Warnings never fail the check, and with no
network or no remote it says `could not reach the remote` and goes on. A repo that lacks the pinned commit still fails.

## What it keeps

| Where | What |
| --- | --- |
| `~/.local/share/omalook/looks/NAME` | the clone of a git look, at its pinned commit |
| `~/.local/share/omalook/registry/NAME.json` | looks you added |
| `~/.local/state/omalook/state.json` | your earlier theme, the current look, the extras omalook turned on |
| `~/.local/state/omalook/looks/LOOK.json` | your remembered StartBar tweaks of each look (and `_baseline.json`, the first-visit baseline) |

Nothing else of yours is touched except through a look's own installer and extras.

## Testing

`scripts/check` runs shellcheck, validates the shipped looks (and that they match the repos' own `omalook.json` at the
pinned commit when those sit in `~/github`; `scripts/check-pins` fails when such a repo lacks the pinned commit: `git fetch` it, and warns when its main is ahead of the pin), and `tests/omalook.sh`: fake looks, a scratch `HOME`, a stub `omarchy`,
prompts answered through a real pty. It covers set on an installed look, on a missing look answering n and y, `--yes`,
no terminal, first-switch-only recording, `stock` keeping the theme files, a foreign folder, offline and wrong-commit
failures, an owner's extra left alone, a failing extra, `add`, `remove`, the chain of earlier themes (with a loop and a
look that records nothing), dressed themes (recognised, `stock` back to the source theme, a gone source, a foreign
`.dressed` not claimed), `dress` and `accent` (each form passed through, `--look`, awkward arguments kept, the exit status, no
`dress` key, stock, a pin that lacks the command, the manifest check), looks' own extras adopted, `install.sh`, and the memory: a tweak in Windows, macOS and stock each
kept through rotations, first visits, a failed switch retried, forget, remove, corrupt and wrong-typed snapshots, unsupported
keys, a pin changed in one look being global, omadows' old `taskbar-memory.json` imported once. `extras` (on, off, twice, a name that is unknown, an extra that is yours, one that fails, your tweaks kept) and `panel`
(install, again, a changed copy, remove, a foreign folder or link refused, no shell running) are covered there too.
`tests/panel/run.sh` loads the panel's QML offscreen in a scratch shell (`quickshell` with `QT_QPA_PLATFORM=offscreen`, no
display) against a stub `omalook`: the model reads the JSON, runs every action with the exact argument list expected, refuses
every bad name, URL and colour, and survives a failing command and a missing `omalook`; the Look cards render from the
fixtures (Windows, macOS, no look in use) and from invented ones (1, 4 and 9 looks with every `layout`, an unknown one and none, long names, a look not installed, a preview that loads and one that is gone: three to a row, no overlap, arrows, Home and End across rows, scrolling to the card, the neutral card), a click asks and Escape cancels with nothing run, the busy page is dimmed and off, the
failure stays in the footer, the error and skeleton states show, and a keyboard scenario sends real key events (QtTest) to
the window; the Extras page (every switch's command, the one you set up yourself refused, busy, a failure, a look with none, a long list,
the keys) and the Themes page's update row are covered the same way. `tests/i18n.sh` checks that every string the plugin asks for is in
`i18n/en.json` and that no string there is unused; `qmllint` runs when there is one. `PANEL_OUT=DIR tests/panel/run.sh` also saves pictures of the
card there. It skips itself without quickshell and an Omarchy checkout. `tests/owner-situation.sh` replays the
real situation with the real omadows and omatosh repos at `~/github`: Omadows active from before omalook, its extras on from its
own installers, `add`, `set windows`, `set macos`, `set windows`, `set stock` ends on the original theme with every
value back (a tweak in each look kept for it), a second `stock` does nothing, a fresh machine keeps its theme, and your own floating default is left alone.
`tests/neumorphism.sh` installs the shipped `neumorphism` look from the local omaneu clone (`~/github/omaneu`) at its pin and runs `list`, `set --yes`, `--mode`, `status --json`, `stock` and `remove` in a scratch home; it skips itself when the clone or the pinned commit is missing. The look's one extra, `depth`, patches an Omarchy git checkout, so the test points `OMARCHY_PATH` at a folder that is not one and checks that nothing is written there.
It never touches your home and never runs `omarchy theme set` for real.

## Licence

MIT, see `LICENSE`. Credits in `CREDITS.md`.
