# TIE/ph Phantom — Star Wars 3D Space Fighter (Godot 4.8)

A 3D Star Wars space combat game built in **Godot 4.8 (Forward+)** featuring the Imperial **TIE/ph Phantom** stealth starfighter, an active Stygium cloaking device, a custom 3D cockpit aligned to the model's exact glass panes, an imported Imperial Star Destroyer capital ship, elongated green white-core Star Wars laser bolts, procedural Star Wars audio, and shootable target dummy waves.

## Play Compiled Windows Executable

Download the standalone compiled **`TIE_Phantom.exe`** (Windows x64, single-file executable with embedded game data — no installation required) from the **[Latest GitHub Release](https://github.com/sholberg92/tie-phantom-starfighter/releases/latest)**.

## Features

- **Imported TIE/ph Phantom, Realistic Ion Engines & Active Stygium Cloaking** — Custom volumetric Mach shock-diamond & flowing plasma ion thruster exhaust (`ion_thruster.gdshader`), cockpit-visible tri-wing leading-edge armor & wingtip nav strobes, retractable landing skids, ventral boarding elevator hatch, and Stygium hexagonal phase-wave cloaking VFX.
- **Immersive Diegetic 3D Cockpit + Instant 3rd-Person Toggle** — Look directly out through the TIE Phantom's exact octagonal glass panes and canopy struts with **4 integrated 3D cockpit MFDs** (overhead tactical status strip, dual-mode 3D radar + Precision Pad 01 Landing Alignment Scope, 5-cannon armament & propulsion panel, and Stygium crystal harmonic display), brushed durasteel PBR cowling, backlit Star Wars rocker switch banks, physical landing gear/hatch levers, and zero floating 2D corner HUD clutter in Cockpit View. Press **`C`** (or **`F5`**) anytime to toggle **1st-Person Cockpit ↔ 3rd-Person Chase**, or **`V`** for **Showcase Orbit**.
- **Imperial Orbital Space Station, Pass-Through Magcon Shield, Landing & On-Foot Boarding** — Fly right through the shimmering *Venator*/*Invisible Hand*-style cyan pass-through hangar containment shield (complete with live pass-through plasma ripples & SFX), deploy landing gear (**`G`**) into precision repulsorlift VTOL mode, touch down with physical Mag-Lock on **Pad 01**, and press **`E`** to ride the TIE Phantom's **ventral elevator exit hatch** down onto the walkable Imperial hangar deck (complete with elevated observation catwalk) and re-board at will!
- **Accurate Star Wars Green Laser Bolts & High-Fidelity Space Vista** — Procedural elongated teardrop green white-core laser bolts, colossal 65× imported Imperial Star Destroyer, seamless 3D Simplex starfield + Nano Banana Star Wars nebula & painted ringed gas giant, 48 high-poly cratered PBR asteroids, procedural Star Wars audio, and shootable target dummy waves.

## Controls

| Input | Action |
| :--- | :--- |
| **Mouse** *(or Arrow Keys)* | Star Wars: Squadrons-style Pitch / Yaw (Captured Mouse, `ESC` to free) |
| **`W` / `S`** / **`X`** | Throttle Up / Slow Down (no reverse in combat) / Snap to 50% Turn Sweet Spot |
| **`A` / `D`** / **`Q` / `E`** | Roll Left / Right / Lateral Micro-Thrusters |
| **`Shift`** / **`R`** | Twin-Ion Afterburner Boost / 360° Barrel Roll |
| **`Left Click` / `Space`** | Fire Green Teardrop Laser Cannons |
| **`F`** or **`1` / `2` / `3`** | Fire Mode: Alternating / Tri-Wing Linked / 5-Cannon Salvo |
| **`Right Click` / `B` / `Ctrl`** | Toggle **Active Stygium Cloaking Device** |
| **`G`** | Deploy/Retract **Landing Gear** (Precision Repulsorlift Mode) / Liftoff when Landed |
| **`Space` / `Shift`** *(Gear Down)* | Repulsorlift Up / Controlled Descent onto Pad 01 |
| **`E`** *(Landed / On Foot)* | Deploy **Ventral Elevator Exit Hatch** to Leave Ship / Re-Board Ship |
| **`W/A/S/D` + `Shift` + `Space`** *(On Foot)* | Walk / Sprint / Jump around the Imperial Hangar Bay & Catwalk |
| **`C` / `F5`** / **`V`** | Toggle **1st-Person Cockpit ↔ 3rd-Person Chase** / Cycle **Showcase Orbit** |
| **`T`** / **`H`** / **`M`** | Reset Target Wave / Toggle Controls / Mute Audio |

## Building from Source

Requires **Godot 4.8-stable** (Forward+).

```powershell
# Import assets
Godot_v4.8-stable_win64_console.exe --headless --path . --import

# Run from source
Godot_v4.8-stable_win64.exe --path .

# Export standalone Windows executable
Godot_v4.8-stable_win64_console.exe --headless --path . --export-release "Windows Desktop" "build/windows/TIE_Phantom.exe"
```
