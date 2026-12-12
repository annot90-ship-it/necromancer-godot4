# Necromancer — Irrlicht prototype

This is an isolated C++/Irrlicht technology prototype. It does not replace or modify the Godot project on `main`.

## Goal

Measure a minimal Direct3D 9 scene on the target legacy laptop before deciding whether to port the game.

## Current prototype

- Requests Irrlicht's Direct3D 9 driver explicitly.
- Creates a simple ground plane and a small grid of placeholder units.
- Uses an FPS camera.
- Displays FPS, primitive count and active unit count in the window title.
- No Blender, editor installation, or Godot installation is required to run a packaged build.

## Build requirements

- Windows 7 or later (actual compatibility depends on the Irrlicht binary and installed system components).
- Irrlicht 1.8.5 SDK, built with Direct3D 9 support.
- CMake 3.20+ and a C++17 compiler for developers/build automation.
- For the target laptop, use a 32-bit Windows build initially if its Windows installation is 32-bit; otherwise an x86 build is also a useful compatibility baseline.

Set `IRRLICHT_ROOT` to the extracted Irrlicht SDK directory. It must contain `include/irrlicht.h` and the matching library under `lib/`.

Example:

```powershell
cmake -S . -B build -A Win32 -DIRRLICHT_ROOT="C:/SDK/irrlicht-1.8.5"
cmake --build build --config Release
```

The exact library path/name differs between SDK packages and compiler toolchains. If CMake cannot locate it, set `IRRLICHT_LIBRARY` explicitly.

## Important

This is a rendering and input benchmark scaffold, not yet the complete Necromancer game. No FPS target is claimed until it is built and tested on the actual laptop. Direct3D 9 support must be present in the Irrlicht library being linked.
