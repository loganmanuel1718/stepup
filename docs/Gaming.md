# Gaming test notes

## Steam shows a black window

On the test Mac, Steam opened to a black sign-in window with the default Wine graphics settings. Disabling Chromium GPU acceleration cleared shader errors but left the window black. DXMT alone stalled at the splash screen. The original Steam shortcut rendered the login form with DXVK.

1. Close Windows apps in the bottle and choose **… → Stop bottle** if it is still running.
2. Choose **Bottle settings → Graphics → DXVK · Recommended for Steam** and save.
3. Launch Steam from the original shortcut. If DXVK is unavailable, check which Wine installation is selected in Settings.

StepUp uses the DXVK libraries installed alongside Wine. The tested WhiskyWine 4.8.11 package has x86 and x64 D3D11 libraries and only an x86 DXGI library. StepUp restores Wine's own x64 DXGI when switching from DXMT. It refuses to replace unknown graphics files. This affects the entire bottle, so consider keeping Steam in its own bottle. The [Whisky Steam guide](https://github.com/frankea/Whisky/blob/main/docs/SteamCompatibility.md) has more background on graphics compatibility.

## Endless Sky

The [Windows x64 build of Endless Sky 0.11.4](https://github.com/endless-sky/endless-sky/releases/tag/v0.11.4) ran separately from Steam. Its OpenGL 2 fallback initially failed shader compilation. These were the steps used for the successful test.

1. Extract the Windows ZIP inside the bottle's C drive.
2. Place the x64 `opengl32.dll` and `libgallium_wgl.dll` from the [Mesa 26.3.1 MinGW release for Windows](https://github.com/pal1000/mesa-dist-win/releases/tag/26.3.1) beside `Endless Sky.exe`. Keep those files local to the game.
3. In **Wine settings → Applications**, add and select `Endless Sky.exe`. Under **Libraries**, set `opengl32` to **Native then Builtin** for that program. The tested registry value was `native,builtin` for `opengl32` in `HKCU\Software\Wine\AppDefaults\Endless Sky.exe\DllOverrides`.
4. Add the game's EXE as a shortcut and launch it. To undo the workaround, close the game, remove the program-specific override and remove the two Mesa DLLs you added.

A disposable pilot reached spaceflight with Mesa software rendering. The same Windows game opened from the StepUp library while Steam was running. This test did not cover Steam authentication, anti-cheat software or DirectX 12.

## Archive checksums used in testing

| File | SHA-256 |
| --- | --- |
| EndlessSky-win64-v0.11.4.zip | `d795bf08472089ade412fa3d1167bb6f0ee0cb553025a930328d635de6364ccc` |
| mesa3d-26.3.1-release-mingw.7z | `c7d8c39f43a248a06debb5523d39facb58d0e029e0334ed49bfd23273e4809cf` |
