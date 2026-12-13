# Xbox achievement toast for Steam Achievement Notifier

Makes [Steam Achievement Notifier](https://github.com/SteamAchievementNotifier/SteamAchievementNotifier) (SAN) notifications look and move like the achievement toast in the Xbox Game Bar on Windows. Steam, RetroAchievements or anything else SAN tracks gets the same notifications as an Xbox game.

![The Achievement, Rare and 100% toasts in Windows' default blue accent](docs/demo.gif)

- **Achievement:** the ripples, the Xbox logo turning into the trophy, the pill sliding out and the text rolling over to the description.
- **Rare:** the diamond, the laurel growing around the icon, and the gleam.
- **100% (Mythic):** the star animation, glow, pulses, light rays, sparkles and the larger laurel.

It isn't an approximation: the layout, every animation's timing and easing, and the artwork are Game Bar's own. The installer reads them from your PC, and your Windows accent colour sets the colours, as it does in Game Bar.

## Requirements

- Windows 10 or 11 with the **Xbox app** and **Xbox Game Bar** installed (both from the Microsoft Store).
- **Steam Achievement Notifier 2.x**, run at least once, with **Settings > Advanced > Use Custom App Files** turned on once. That creates the folder the preset goes into.

## Install

1. Download the [latest release](https://github.com/sharkusmanch/san-xbox-toast/releases/latest) (**Source code (zip)**) and extract it.
2. In PowerShell, in the extracted folder:

   ```powershell
   powershell -ExecutionPolicy Bypass -File .\install.ps1 -Configure -Sounds
   ```

The script stops SAN, installs the preset and starts SAN again. Then use **Show Test Notification** in SAN on the Main, Rare and 100% tabs.

| Option | What it does |
|---|---|
| *(none)* | Builds the preset and installs it over SAN's **XB Modern** preset. Your SAN settings are not touched. |
| `-Configure` | Also sets SAN up for it: turns on custom files; sets every notification type to XB Modern at scale 100, bottom centre and your accent colours; puts the achievement name in screenshots (see **Screenshots** below); and turns off hardware acceleration (see **HDR displays** below). `config.json` is backed up first. |
| `-Sounds` | With `-Configure`, uses the Xbox app's own achievement, rare and Mythic sounds. |
| `-Colors` | `Accent` (default): your Windows accent colour, as Game Bar does. `Steam`: Steam's navy pill, steel-blue icon and light-blue ripple. Or your own three hex colours for pill, icon and ripple: `-Colors '#1B2838,#2A475E,#66C0F4'`. Applied with `-Configure`. |
| `-KeepHardwareAcceleration` | With `-Configure`, leaves SAN's hardware acceleration on. |
| `-BuildOnly` | Only builds the preset and `build\preview.html`. Open that page in a browser to watch the toast without SAN. |

Without `-Configure`, set these in SAN yourself: **Use Custom App Files** (Advanced) on; for each type, preset **XB Modern**, **Scale 100** and, for screenshots, title and description as the screenshot elements. Your accent colours go in primary (pill, accent Dark 1), secondary (icon, accent) and tertiary (first ripple, accent Light 1). The installer prints the three values.

**HDR displays:** with hardware acceleration on, SAN's window renders about 1.5x too bright on an HDR desktop. That washes out every SAN notification, not just this one. **Settings > OS > Disable Hardware Acceleration** fixes it, and `-Configure` turns it on.

Each [release](https://github.com/sharkusmanch/san-xbox-toast/releases) lists the SAN, Xbox app and Game Bar versions it was tested with, and the installer prints its own version first.

**Screenshots:** SAN draws a still copy of the toast onto its achievement screenshots, frozen at the start, before the text rolls over to the achievement name. Its **screenshot elements** setting picks the text. With unlock message and title, the copy reads "Achievement unlocked"; with title and description, it reads the achievement name with its Gamerscore. `-Configure` sets title and description for every type.

**After a SAN update or a new accent colour**, run the installer again (with the same `-Colors`, if you used it). SAN updates can replace the custom files, and the colours are stored in SAN's settings.

SAN's original XB Modern preset is saved to `%LOCALAPPDATA%\Steam Achievement Notifier (V2.0)\xboxone-stock-preset` the first time. Copy it back over `customfiles\notify\presets\xboxone` to undo.

## How it works

Game Bar's toast is three XAML pages compiled into Game Bar's resources: `EnhancedToastPanel`, `EnhancedGleamToastPanel` and `EnhancedAuroraToastPanel`. Decompiled (with [XbfTools](https://github.com/chausner/XbfTools)), they give every element's size and position and every storyboard keyframe with its easing. `dev/gen.py` turns those timelines into CSS animations. The artwork is sprite sheets played as flipbooks at 30 fps, with hold frames. The laurels are drawn in code (`GameBar.LaurelHalf`); their leaf and stem paths are strings inside `GameBar.exe`.

`install.ps1` assembles the preset on your PC:

- copies the sprite sheets from the Xbox app and Game Bar, and cuts them into the strips the CSS steps through;
- reads the laurel paths from `GameBar.exe`;
- takes the Gamerscore glyph from the Xbox app;
- reads your accent colours from the registry.

SAN loads custom presets as HTML and CSS (no scripts), and the toast is built from those alone.

Known differences: the laurel's leaf angles and pop-in timing are estimated, since Game Bar computes them in code. Like Game Bar's toast, it shows the trophy, diamond or star rather than the achievement's own picture.

## Development

- `dev/static.css`: layout and styling.
- `dev/gen.py`: the Game Bar timelines. Run it to regenerate `preset/styles.css`.
- `dev/counts.json`: the frame counts the CSS expects; the installer checks them.
- `preset/index.template.html`: the markup; the installer adds the laurels.

To check timing, run `install.ps1 -BuildOnly` and open `build\preview.html?type=rare&t=1.4` to freeze the toast at 1.4 s. `type` is `main`, `rare` or `plat`.

## Legal

This repository contains only original code. Apart from `docs/demo.gif`, a recording of the finished toast, it includes no Microsoft images, sounds or binaries. The installer reads them from the Xbox app and Game Bar already installed on your PC, and the result stays on your PC. Xbox, Xbox Game Bar and the Xbox logo are trademarks of Microsoft. This project isn't affiliated with or endorsed by Microsoft or the Steam Achievement Notifier project.

MIT licence.
