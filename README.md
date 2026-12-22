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

Put `omalook` on your `PATH` (`ln -s ~/github/omalook/omalook ~/.local/bin/omalook`). `windows` and `macos` are known
out of the box (`looks/`); `omalook add` registers more.

## What `set` does

1. The look must be known; otherwise the known looks are listed and the exit status is 1.
2. **Installed?** Its theme folders exist and carry the look's marker file (`.omadows`, `.omatosh`). A folder of a
   theme's name that is *not* the look's is somebody's own: omalook refuses, even with `--yes`.
3. **Not installed: it asks first.** Nothing is installed silently:

   ```
   windows is not installed (source: https://github.com/bmaltais/omadows @ 0290713487ea). Install it, with floating taskbar appearance? [y/N]
   ```

   Only `y` installs. `--yes` skips the question. With no terminal and no `--yes`, nothing is changed, the exit status
   is 2 and the exact command to run is printed (`omalook set windows --yes`). Installing is running the look's
   own `install.sh --files-only`, the same installer you would run by hand; omalook has no install logic of its own.
   A look from a git URL is cloned to `~/.local/share/omalook/looks/NAME` at its pinned commit, and the commit is
   checked after checkout. If the clone fails (offline, a private repo you are not signed in for: `gh auth login &&
   gh auth setup-git`) nothing is changed and it says so.
4. **Your earlier theme is recorded once**, at the first switch (`~/.local/state/omalook/state.json`). A second switch
   never records a look's own theme as the original.
5. **Extras:** every extra omalook turned on for another look (or that this look no longer wants) goes off; the look's
   extras go on (the manifest's defaults, or `--extras`). Each extra records and restores its own earlier values (the
   workspace layout, StartBar's keys, your GTK theme). An extra that was **already on** when omalook looked is yours:
   it is left alone, and `stock` does not turn it off. One that fails to turn on is reported and the rest go on.
6. `omarchy theme set` with the look's dark or light theme: `--mode`, else the mode of the current theme.

`stock` turns the extras it manages off first, then sets your earlier theme, then forgets the state. If setting the
theme fails the state stays, so `omalook set stock` can be run again.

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
    "command": ["./extras"],               // extras on|off NAME... and extras status ("NAME on|off" per line)
    "available": [{"name": "floating", "description": "…", "default": true}]
  }
}
```

(The comments above are explanation; the file is plain JSON.) The commands are relative to the repo, run from its
folder. A look is code that runs as you: add only sources you trust. The prompt shows the source and commit first.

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
failures, an owner's extra left alone, a failing extra, `add`, and `remove`. It never touches your home and never runs
`omarchy theme set` for real.

## Licence

MIT, see `LICENSE`. Credits in `CREDITS.md`.
