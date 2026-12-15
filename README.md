# Xbox achievement toast for Steam Achievement Notifier

Makes [Steam Achievement Notifier](https://github.com/SteamAchievementNotifier/SteamAchievementNotifier) (SAN) notifications look and move like the achievement toast in the Xbox Game Bar on Windows. Steam, RetroAchievements or anything else SAN tracks gets the same notifications as an Xbox game.

![Three animated notifications in Windows blue showing a trophy for Achievement, a diamond for Rare and a glowing star for Mythic](docs/demo.gif)

The demo plays all three toasts together for comparison. To hear each one with its Xbox sound, use the [local preview](#development).

- **Achievement:** the ripples, the Xbox logo turning into the trophy, the pill sliding out and the text rolling over to the description.
- **Rare:** the diamond, the laurel growing around the icon, and the gleam.
- **100% (Mythic):** the star animation, glow, pulses, light rays, sparkles and the larger laurel.

The preset uses Xbox artwork from your PC and timing data from Game Bar's compiled XAML. Some details are estimated or adapted for Chromium.

## Requirements

- Windows 10 or 11 with the **Xbox app** and **Xbox Game Bar** installed (both from the Microsoft Store).
- **Steam Achievement Notifier 2.x**, run at least once, with **Settings > Advanced > Use Custom App Files** turned on once. That creates the folder the preset goes into.

## Install

1. Download the [latest release](https://github.com/sharkusmanch/san-xbox-toast/releases/latest) (**Source code (zip)**) and extract it.
2. In PowerShell, in the extracted folder:

   ```powershell
   powershell -ExecutionPolicy Bypass -File .\install.ps1 -Configure -Sounds
   ```

Keep the `lib`, `dev` and `preset` directories beside the script. If SAN is running, keep the terminal visible. Closing SAN 2.0.1 hides its window. When prompted, choose **Exit** in its tray menu within 30 seconds. The installer cancels if SAN remains open. It restarts the instance that was running after installation. Use **Show Test Notification** on each tab to check the result.

For Steam colours, add `-Colors Steam`. To preview before installing, run `.\install.ps1 -BuildOnly -Colors Steam` and open `build\preview.html`.

| Option | What it does |
|---|---|
| *(none)* | Builds the preset and installs it over SAN's **XB Modern** preset. Your SAN settings are not touched. |
| `-Configure` | Enables custom files, sets XB Modern at scale 100 and bottom centre, applies colours, text, duration and screenshot elements, and disables hardware acceleration. Updates each category and its enabled theme. Backs up `config.json` first. |
| `-Sounds` | With `-Configure`, uses the Xbox app's own achievement, rare and Mythic sounds. |
| `-Colors` | `Accent` (default): your Windows accent colour, as Game Bar does. `Steam`: Steam's navy pill, steel-blue icon and light-blue ripple. Or your own three hex colours for pill, icon and ripple: `-Colors '#1B2838,#2A475E,#66C0F4'`. Applied with `-Configure`. |
| `-KeepHardwareAcceleration` | With `-Configure`, preserves the existing hardware acceleration setting. |
| `-BuildOnly` | Builds the preset and preview without installing. Use separately from configuration switches. |
| `-OutDir` | Local build directory, default `build`. Keep it separate from SAN. Unrecognized preset and preview output is rejected. |
| `-SanDir` | Alternate SAN data directory. Close any application using it first. Process control applies only to the default directory. |
| `-ConfigPath` | With `-Configure`, selects an existing SAN configuration file. Defaults to `config.json` in the SAN directory. |

### Text and timing

The installer uses localized Xbox resources where available. The English defaults below include **estimated SAN display times**. SAN can play audio in the toast window, so the window stays open briefly after the artwork disappears to let the chime fade.

| SAN type | Opening text | SAN display time | Title and second message |
|---|---|---|---|
| Main, Semi | Achievement unlocked | 11 s | Achievement title, then description |
| Rare | Rare Achievement unlocked | 11 s | Achievement title, then description |
| 100% | Mythic Achievement unlocked! | 13 s | Game title, then “Completed all original achievements” |
| Set | Achievement set complete | 13 s | Set title, then game title |

The timing estimates come from two Xbox recordings covering one regular, two Rare and one Mythic unlock. The table shows seconds from the start of the matching Xbox sound at the default SAN display time. Both recordings show a controller prompt and may differ from Windows Game Bar. The theme keeps the description visible in place of that prompt.

| Toast | Pill starts opening | Text rolls over | Exit starts | Pill gone | Last ripple gone |
|---|---:|---:|---:|---:|---:|
| Main, Semi | 1.48 | 4.35 | 8.53 | 9.18 | 10.17 |
| Rare | 1.47 | 4.27 | 8.50 | 9.15 | 10.13 |
| Mythic | 1.50 | 4.37 | 10.10 | 10.75 | 11.73 |

Main and Semi share the regular trophy animation. Set uses Mythic timing, with the last chime peaking around 11.8 seconds. A longer display time keeps the description visible longer. Short windows move the text change earlier to leave room for the exit. Audio startup latency and leading silence in custom sound files can affect synchronization.

SAN decides when an achievement or completion is earned. Its 100% condition can differ from [Xbox's original-achievement requirement](https://news.xbox.com/en-us/2026/09/29/xbox-insiders-october-2026-console-features-4/). SAN supplies the displayed score from rarity. The Gamerscore glyph is visual.

To keep your own text and timings, omit `-Configure`. Enable **Use Custom App Files**, select **XB Modern** at **Scale 100** and choose unlock message, title and description as live elements. The installer prints colours in primary (pill), secondary (icon) and tertiary (first ripple) order.

On HDR displays, SAN may appear too bright. `-Configure` enables **Settings → OS → Disable Hardware Acceleration** by default.

Each [release](https://github.com/sharkusmanch/san-xbox-toast/releases) lists the SAN, Xbox app and Game Bar versions it was tested with, and the installer prints its own version first.

For screenshots, the preset renders a fully opened still with the title visible. `-Configure` unlinks screenshot elements and selects title and description for every type.

### Updates and recovery

**After a SAN update or a new accent colour**, run the installer again (with the same `-Colors`, if you used it). SAN updates can replace the custom files, and the colours are stored in SAN's settings.

The installer checks the requested assets and settings before interrupting SAN. It stages replacements and rolls back on installation or restart errors. If recovery itself fails, the installer reports the retained staging paths. Keep these files private because settings may contain credentials.

To undo, exit SAN. In `%LOCALAPPDATA%\Steam Achievement Notifier (V2.0)`, restore the first saved `xboxone-stock-preset` folder as `customfiles\notify\presets\xboxone`. If you used `-Configure`, restore the desired `config.json.bak-*` beside the original as `config.json`. This restores other settings from that point in time too. Restart SAN.

## How it works

Game Bar's toast is three XAML pages compiled into Game Bar's resources: `EnhancedToastPanel`, `EnhancedGleamToastPanel` and `EnhancedAuroraToastPanel`. Decompiled (with [XbfTools](https://github.com/chausner/XbfTools)), they give every element's size and position and every storyboard keyframe with its easing. `dev/gen.py` turns those timelines into CSS animations. The artwork is sprite sheets played as flipbooks at 30 fps, with hold frames. The laurels are drawn in code (`GameBar.LaurelHalf`); their leaf and stem paths are strings inside `GameBar.exe`.

`install.ps1` assembles the preset on your PC:

- copies the sprite sheets from the Xbox app and Game Bar, and cuts them into the strips the CSS steps through;
- reads the laurel paths from `GameBar.exe`;
- takes the Gamerscore glyph from the Xbox app;
- reads your accent colours from the registry.

SAN loads custom presets as HTML and CSS (no scripts), and the toast is built from those alone.

### Visual reference

The reference system used SAN 2.0.1, Xbox app 2701.1001.42.0 and Game Bar 7.326.11042.0.

- **Measured** geometry includes the 100 px pill, 530 px content limit, 460 px text limit and 26 px text. The generator uses storyboard keyframes, Bézier control points and sampled exponential curves. The aurora runs at 8 fps.
- **Adapted** effects include an SVG tint on the Mythic base under separate white highlights, a centred width-limited aurora and a 100 ms shadow ramp during opening to suppress the compressed shadow edge.
- **Estimated from the recordings** are the expansion offsets, text rotation, exit timing and the placement and stagger of the leaves. The leaves grow after expansion and retract from the tips first. The regular toast keeps Game Bar's icon offset and shadow styling. Font rendering, colour management and runtime placement can vary.

## Development

- `dev/static.css`: layout and styling.
- `dev/gen.py`: the Game Bar timelines. Run it to regenerate `preset/styles.css`.
- `dev/counts.json`: the frame counts the CSS expects; the installer checks them.
- `preset/index.template.html`: the markup; the installer adds the laurels.

The preview loads installed SAN base styles when available and has a standalone fallback. Open `build/preview.html?type=plat&t=4.5&bg=light` to inspect a frame. Controls adjust toast type, duration, freeze time, layer, palette and screenshot mode. URL parameters also accept `title`, `desc`, `unlockmsg`, `gs`, `scale` and `clean=1`.

For a sound check, select a toast and click **Apply**, then use **Sync to Xbox sound**. Play, pause and seek in the audio player to drive the animation from the local Xbox app MP3. The preview can play the entire track, including its quiet tail. It leaves SAN's sound selections alone.

```powershell
python dev/gen.py
python tests/test_motion.py
.\install.ps1 -BuildOnly -Colors Steam
python -m pip install playwright Pillow
python tests/visual.py --browser msedge --capture
```

Select `--browser chrome` to use Chrome. The test seeks every 1/60 second at 1×, inspects key frames at simulated 100%, 125%, 150% and 200% display scaling, and compares early and late screenshots. `--capture` saves inspection frames locally under the build directory. These are Chromium checks. Live unlock timing and HDR playback still require on-device comparison.

Run `Invoke-Pester -Path tests/Installer.Tests.ps1 -Output Detailed` with Pester 5 or newer in Windows PowerShell 5.1 and PowerShell 7. The integration tests read the installed Xbox packages and use disposable SAN fixtures. Process control tests use mocks.

## Legal

This repository contains only original code. Apart from `docs/demo.gif`, a recording of the finished toast, it includes no Microsoft images, sounds or binaries. The installer reads them from the Xbox app and Game Bar already installed on your PC, and the result stays on your PC. Xbox, Xbox Game Bar and the Xbox logo are trademarks of Microsoft. This project isn't affiliated with or endorsed by Microsoft or the Steam Achievement Notifier project.

MIT licence.
