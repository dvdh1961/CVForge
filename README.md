# CVForge

![CVForge logo](CVForge/CVForge_Logo.webp)

CVForge is a ColecoVision-compatible FPGA core for the **Sipeed Tang Primer 25K Dock**. Load your games from an SD card, connect a USB gamepad, and play over HDMI.

Developed by **DannyVdH**, the creator of ADAM+.

![CVForge game selection menu](CVForge1.png)

---

## 💾 Downloads

[![release](https://img.shields.io/badge/Latest%20release-windows8+_64_ZIP-green.svg)](https://github.com/dvdh1961/CVForge/releases/download/0.1.12.26/FPGA_CVFORGE_0.1.12.26.zip)
![Current Release](https://img.shields.io/badge/Version-V0.1.12.26-yellow)
![Downloads](https://img.shields.io/badge/dynamic/json?url=https://raw.githubusercontent.com/dvdh1961/CVForge/main/stats/downloads.json&label=Downloads&query=display_total&color=orange)

![Stars](https://img.shields.io/github/stars/dvdh1961/CVForge)
![Issues](https://img.shields.io/github/issues/dvdh1961/CVForge)

[![Support me on Patreon](https://img.shields.io/badge/Support%20me%20on-Patreon-FF424D?style=for-the-badge&logo=patreon&logoColor=white)](https://www.patreon.com/cw/DannyVdH)

---

## 🚀 Versions

Version 0.1.12.26 FPGA
## Features

| Feature | Details |
| --- | --- |
| Video | 720p HDMI output with optional EPX scaling |
| F18A | Selectable F18A support. The core allows up to 32 sprites per scanline with F18A enabled and four in standard mode. |
| Super Game Module | Built-in SGM support |
| Audio | SN76489 and AY-compatible audio mixed over HDMI |
| Controllers | Support for two compatible USB gamepads |
| Game loading | On-screen ROM browser for FAT32 SD cards |

## What you need

- A Sipeed Tang Primer 25K Dock
- A 5 V USB power supply and a USB data cable for programming
- An HDMI display and cable
- A FAT32-formatted SD card with ColecoVision ROMs you can legally use
- A compatible USB gamepad and a USB hub if needed for a second controller

## Quick start

1. Obtain the CVForge `.fs` bitstream for the Tang Primer 25K Dock.
2. Connect the board to your computer and use the Wingo programmer to write the prebuilt `.fs` bitstream directly to the Tang Primer 25K Dock. No compilation is required. Choose SRAM programming for a temporary test or flash programming to keep CVForge installed after power-off.
3. Insert the FAT32 SD card, connect HDMI, and plug in your gamepad.
4. Use the D-pad to browse the ROM list and press **Start** to launch the selected game.

## Menu controls

| Button | Action |
| --- | --- |
| D-pad | Browse the ROM list |
| Start | Launch the selected ROM |
| A | Toggle F18A |
| B | Toggle SGM |
| X | Toggle EPX |

Enable SGM for games that require the Super Game Module. F18A mode raises the per-scanline sprite limit. Games that cycle their own sprites can still show flicker.

## Build from source

The bundled Gowin project is an earlier source snapshot. The menu controls and F18A sprite limits above describe the later combined menu and F18A update.

1. Open [`CVForge/hdmi.gprj`](CVForge/hdmi.gprj) in Gowin EDA.
2. Run **Run All** to synthesize the core, place and route it, and generate the `.fs` bitstream.
3. Load the resulting bitstream into SRAM and verify video, sound, and controller input before programming flash.

## Feedback

For compatibility reports, open a GitHub issue with the CVForge build, the game or controller model, the active F18A, SGM and EPX settings, and the steps to reproduce the issue.
