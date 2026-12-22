# omalook

Switch the whole desktop look of [Omarchy](https://omarchy.org) in one step:

```bash
omalook set windows        # the Windows 11 look (omadows)
omalook set macos          # the macOS look (omatosh)
omalook set stock          # back to the theme you had, every extra off
```

Omarchy's own picker already lists every installed theme, and `omarchy theme set` switches one. omalook is not a second
picker. It adds what a *look* needs on top of a theme: the bundle of opt-in extras (floating windows, a taskbar, an
Alt+Tab switcher, a settings panel, the GTK theme and icons inside apps) turned on with the look and turned off, with
your earlier values put back, when you leave it. It is one bash script plus `jq` and `git`. No daemon, no root.

## Commands

| Command | What it does |
| --- | --- |
| `omalook list` | The known looks: installed or not, their themes and where they come from. |
| `omalook status` | The look omalook switched to, your earlier theme, and each installed look's extras (on/off). |
| `omalook set LOOK [--mode dark\|light] [--extras a,b\|all\|none] [--yes]` | Switch to a look (below). |
| `omalook set stock` | Restore your earlier theme and turn off every extra omalook turned on. No theme file is deleted. |
| `omalook install LOOK` | Install a look's theme files only: no extras, no theme switch. |
| `omalook remove LOOK [--yes]` | Uninstall a look completely (through `stock` first when it is the current one). |
| `omalook add PATH\|GIT-URL [--commit SHA]` | Register a look from its `omalook.json`. |
| `omalook validate PATH\|FILE` | Check a look's `omalook.json`. |

Put `omalook` on your `PATH` with `./install.sh` (a symlink `~/.local/bin/omalook` to this folder's script; it refuses a
file or link of that name that is not its own, and `./install.sh --uninstall` removes the link). `windows` and `macos` are
known out of the box (`looks/`); `omalook add` registers more.

## What `set` does

1. The look must be known; otherwise the known looks are listed and the exit status is 1.
2. **Installed?** Its theme folders exist and carry the look's marker file (`.omadows`, `.omatosh`). A folder of a
   theme's name that is *not* the look's is somebody's own: omalook refuses, even with `--yes`.
3. **Not installed: it asks first.** Nothing is installed silently:

   ```
   windows is not installed (source: https://github.com/bmaltais/omadows @ 0290713487ea). Install it, with floating taskbar topbar appearance? [y/N]
   ```

   Only `y` installs. `--yes` skips the question. With no terminal and no `--yes`, nothing is changed, the exit status
   is 2 and the exact command to run is printed (`omalook set windows --yes`). Installing is running the look's
   own `install.sh --files-only`, the same installer you would run by hand; omalook has no install logic of its own.
   A look from a git URL is cloned to `~/.local/share/omalook/looks/NAME` at its pinned commit, and the commit is
   checked after checkout. If the clone fails (offline, a private repo you are not signed in for: `gh auth login &&
   gh auth setup-git`) nothing is changed and it says so.
4. **Your earlier theme is recorded once**, at the first switch (`~/.local/state/omalook/state.json`), and announced:
   `your earlier theme: retro-82 (…)`. A second switch never records a look's own theme as the original. When the
   active theme at the first switch is itself a look's (you installed Omadows before omalook existed), it is not your
   theme: omalook asks that look for the theme it recorded at its install (`extras previous-theme`), and follows the
   chain (omadows → glassy → retro-82) until a theme that no look owns. A loop, or a look that records nothing, ends in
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
6. `omarchy theme set` with the look's dark or light theme: `--mode`, else the mode of the current theme.

`stock` turns the extras it manages off first, then sets your earlier theme and says which and why
(`switching back to retro-82 (…)`), then forgets the state. If setting the theme fails the state stays, so
`omalook set stock` can be run again. With no state at all (an older omalook forgot it) but a look's theme active,
`stock` works the earlier theme out the same way. A second `stock` finds nothing to do.

## A look: `omalook.json`

JSON, because `jq` is already needed and bash cannot read TOML. It ships in the look's repo (omadows and omatosh have
one) and is registered by `omalook add`.

```json
{
  "schemaVersion": 1,
  "name": "windows",                       // what you type; lowercase, not "stock"
  "title": "Windows 11 look (omadows)",
  "marker": ".omadows",                    // the file every installed theme folder of the look carries
  "themes": {"dark": "omadows", "light": "omadows-light"},
  "source": {"git": "https://github.com/bmaltais/omadows"},
  "install": ["./install.sh", "--files-only"],   // theme folders and plugins, no extras
  "uninstall": ["./uninstall.sh"],
  "previousState": "extras",               // each extra records and restores its own earlier values
  "extras": {
    "command": ["./extras"],               // extras on|off NAME..., status, previous-theme (below)
    "available": [{"name": "floating", "description": "…", "default": true}]
  }
}
```

(The comments above are explanation; the file is plain JSON.) The commands are relative to the repo, run from its
folder. The extras command answers two things beyond `on` and `off NAME...`:

- `status`: one line per extra, `NAME off`, `NAME on ours` (on, and the look holds a record of your earlier value) or
  `NAME on` (on, with no such record: not the look's). A look that never says `ours` has every extra that is on
  counted as yours.
- `previous-theme`: the one theme the look's installer recorded as the one to go back to (nothing if none). Used to
  find your own theme when a look's theme is active at the first switch. A look is code that runs as you: add only sources you trust. The prompt shows the source and commit first.

The **commit pin is not in the manifest** (a commit cannot name itself). It lives in the entry omalook keeps: built-ins in
`looks/NAME.json` (made by `scripts/pin NAME REPO`), your own in `~/.local/share/omalook/registry/NAME.json` (made by
`omalook add GIT-URL`, which pins the commit it cloned). An entry is the manifest plus `source.commit`, so omalook
knows the theme names and extras without fetching; after checkout it refuses a repo whose `omalook.json` differs from
the registered one. `omalook add PATH` registers a folder instead and reads its manifest live: for a look under
development, with no clone and no pin.

## What it keeps

| Where | What |
| --- | --- |
| `~/.local/share/omalook/looks/NAME` | the clone of a git look, at its pinned commit |
| `~/.local/share/omalook/registry/NAME.json` | looks you added |
| `~/.local/state/omalook/state.json` | your earlier theme, the current look, the extras omalook turned on |

Nothing else of yours is touched except through a look's own installer and extras.

## Testing

`scripts/check` runs shellcheck, validates the shipped looks (and that they match the repos' own `omalook.json` at the
pinned commit when those sit in `~/github`), and `tests/omalook.sh`: fake looks, a scratch `HOME`, a stub `omarchy`,
prompts answered through a real pty. It covers set on an installed look, on a missing look answering n and y, `--yes`,
no terminal, first-switch-only recording, `stock` keeping the theme files, a foreign folder, offline and wrong-commit
failures, an owner's extra left alone, a failing extra, `add`, `remove`, the chain of earlier themes (with a loop and a
look that records nothing), looks' own extras adopted, `install.sh`. `tests/owner-situation.sh` replays the
real situation with the real omadows and omatosh repos at `~/github`: Omadows active from before omalook, its extras on from its
own installers, `add`, `set windows`, `set macos`, `set windows`, `set stock` ends on the original theme with every
value back, a second `stock` does nothing, a fresh machine keeps its theme, and your own floating default is left alone.
It never touches your home and never runs `omarchy theme set` for real.

## Licence

MIT, see `LICENSE`. Credits in `CREDITS.md`.
