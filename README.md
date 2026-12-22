# TIE/ph Phantom — Star Wars 3D Space Fighter (Godot 4.8)

A 3D Star Wars space combat game built in **Godot 4.8 (Forward+)** featuring the Imperial **TIE/ph Phantom** stealth starfighter, an active Stygium cloaking device, a custom 3D cockpit aligned to the model's exact glass panes, an imported Imperial Star Destroyer capital ship, elongated green white-core Star Wars laser bolts, procedural Star Wars audio, and shootable target dummy waves.

## Play Compiled Windows Executable

Download the standalone compiled **`TIE_Phantom.exe`** (Windows x64, single-file executable with embedded game data — no installation required) from the **[Latest GitHub Release](https://github.com/sholberg92/tie-phantom-starfighter/releases/latest)**.

## Features

- **Imported TIE/ph Phantom & Active Stygium Cloaking VFX** — Front-to-back cyan/violet hexagonal phase wave dissolve, refractive optical stealth silhouette (*Rebel Assault II* homage), and animated cyan hex-ripples across the canopy glass.
- **Custom 3D Cockpit Interior + Instant 3rd-Person Toggle** — Look directly out through the TIE Phantom's exact octagonal glass panes and canopy struts with 3 live `SubViewport` Imperial MFDs (3D radar shifting to cyan stealth mode, 5-cannon armament schematic, and Stygium crystal harmonic display), animated twin-grip TIE control yoke, throttle lever, spinning Stygium crystal core, and holographic gunsight. Press **`C`** (or **`F5`**) anytime while flying to toggle seamlessly between **1st-Person Cockpit** and **3rd-Person Chase** view, or **`V`** for **Showcase Orbit**.
- **Accurate Star Wars Green Laser Bolts** — Procedural lathe-revolved elongated teardrop bolts with blinding HDR pure-white inner cores and emerald-green plasma mantles firing with smart convergence from all 5 cannons (3 tri-wing + 2 chin) across 3 fire modes.
- **Imperial Star Destroyer & Target Dummies Arena** — Dogfight alongside a colossal 65× imported Imperial Star Destroyer against escalating waves of Imperial bullseye training drones, armored target rings, patrolling Rebel-style fighter dummies (whose sensors lose lock when you cloak for **Stygium Ambush** kill bonuses), and heavy orbital defense turrets.
- **Procedural Star Wars Audio** — Synthesized Twin-Ion-Engine howl (speed/boost/cloak modulated), TIE green laser blasts, Stygium cloak phase-shimmer SFX, target lock chirps, shield hits, and explosions.

## Controls

| Input | Action |
| :--- | :--- |
| **Mouse** *(or Arrow Keys)* | Star Wars: Squadrons-style Pitch / Yaw (Captured Mouse, `ESC` to free) |
| **`W` / `S`** / **`X`** | Throttle Up / Slow Down (no reverse) / Snap to 50% Turn Sweet Spot |
| **`A` / `D`** / **`Q` / `E`** | Roll Left / Right / Lateral Micro-Thrusters |
| **`Shift`** / **`R`** | Twin-Ion Afterburner Boost / 360° Barrel Roll |
| **`Left Click` / `Space`** | Fire Green Teardrop Laser Cannons |
| **`F`** or **`1` / `2` / `3`** | Fire Mode: Alternating / Tri-Wing Linked / 5-Cannon Salvo |
| **`Right Click` / `B` / `Ctrl`** | Toggle **Active Stygium Cloaking Device** |
| **`C` / `F5`** | Toggle **1st-Person Cockpit ↔ 3rd-Person Chase** while flying |
| **`V`** | Cycle all cameras (**Cockpit / 3rd-Person / Showcase Orbit**) |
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
