# StepUp

StepUp is a native Mac app for running Windows games and programs with Wine. Create a bottle for each game, install an EXE or MSI, and launch it from your library. Each bottle has its own Windows drive, settings and shortcuts.

**Early testing build.** You'll need Xcode and an existing Wine installation. StepUp ships as source. It doesn't include Wine, Steam, games or a notarized app download.

![StepUp showing a Windows 11 bottle with shortcuts and tools](docs/StepUp.png)

## Build it on your Mac

Use macOS 14 or later and Xcode with Swift 5.10 or newer. The Swift app has no external package dependencies.

```sh
git clone https://github.com/loganmanuel1718/stepup.git
cd stepup
Scripts/package.sh
open dist/StepUp.app
```

The script builds and signs a local copy for your Mac. On Apple silicon, x86-64 Wine builds need Rosetta. StepUp looks for installed Whisky libraries, Wine Stable, Wine Devel, Wine Staging and common package manager paths. If detection fails, go to **Settings → Choose executable** and select a trusted `wine` or `wine64` executable with `wineserver` in the same directory.

## Try a game

1. Click **New bottle**. Give it a name, choose a Windows profile and select a graphics backend. For the Windows Steam client, try **DXVK** if available.
2. Click **Install app** and choose a trusted installer. For a portable game, use **Run file** or drop the EXE into StepUp. Select **Save as a shortcut** to keep it in your library.
3. Click the game's tile to play. If setup finishes without a tile, use **… → Find installed shortcuts** or **Add shortcut** and select the installed EXE.
4. If it fails, check **Activity** for the launch log. For Windows shortcuts, the exit code describes the handoff to the target. The game may keep running after that.

Wine can access files on your Mac. Only run programs you trust. Save your work before stopping a bottle because this closes all its Windows processes.

## What works so far

Tests ran on an M5 Pro with macOS 27.2 and Wine 11.19 from WhiskyWine 4.8.11. Other setups need testing.

| Test | Result |
| --- | --- |
| Windows Steam client | Switching to DXVK fixed a black sign-in window. Signing in and launching a game from a Steam library are still unverified. |
| [Endless Sky for Windows](https://github.com/endless-sky/endless-sky/releases/tag/v0.11.4) | Reached spaceflight in a standalone test with Mesa software rendering. The stock OpenGL fallback failed to compile shaders. [Setup notes](docs/Gaming.md) |
| Direct3D 11 | A small Win64 test program created a hardware device at feature level 11.0 with DXMT. |
| Installation and shortcuts | A test MSI installed a Windows desktop shortcut that StepUp found and ran. |

**Want to help?** [Report a game you tried](https://github.com/loganmanuel1718/stepup/issues/new?template=game-report.yml). Even a game that works is useful to hear about. Include the Mac chip, macOS version, Wine version and graphics backend. Remove account details and personal paths before sharing any log excerpts.

## Manage bottles

- **Bottle settings** controls the Windows profile, graphics, Retina resolution and logging. Stop the bottle before changing graphics. StepUp offers DXVK and DXMT when it finds the matching libraries beside Wine.
- **… → Duplicate bottle** copies a stopped prefix and its shortcuts. External EXEs stay at their original paths. **Remove shortcut** leaves the program installed. Use **Uninstaller** to remove a program.
- StepUp stores bottles in `~/Library/Application Support/StepUp/Bottles/<UUID>/`. Moving a bottle to the Trash includes its C drive, settings and logs. Keep a backup of important saves.
- **Settings** selects the Wine runtime shared by all bottles. Return to Wine graphics and back up your bottles before changing or removing a runtime. Changing Wine versions can update prefixes.

## Tests

Run `swift test` for the default suite. The live test is opt-in. With Wine and Rust installed, run `Scripts/test-wine.sh` to build a small MSI fixture and exercise installation, shortcuts and duplication in temporary bottles. Cargo fetches test-only dependencies.

To include the Direct3D check, install LLVM's `llvm-dlltool` and `lld` or set `DLLTOOL` and `LLD` to their paths. With DXMT available, run the following.

```sh
export STEPUP_TEST_D3D="$(Scripts/graphics-probe.sh)"
Scripts/test-wine.sh
```

## License

StepUp is available under the [MIT License](LICENSE). Wine, Whisky, DXVK, DXMT, Mesa and the games you install have their own licenses.
