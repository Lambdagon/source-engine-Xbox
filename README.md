# Source Engine on the Xbox one! 

This is a WIP project of the Source Engine running on the Xbox one and Series consoles natively. 

# Requirements:
- An Xbox one or Series console with developer mode activated (currently only tested on the day one xbox one model and a series X) 
- A copy of Half-Life 2 on steam (This project does not ship any of the games assets for what should be obvious reasons)
- Git, Python 3.11+, PowerShell 7, CMake and Ninja.
- Visual Studio 2022 with C++/UWP tools (including C++/CX) and Windows SDK **10.0.26100.0**.
- **Half-Life 2** and **Source SDK Base 2013 Singleplayer** through Steam. 

SDK Base is only needed when building*

# Building for UWP (WIP INSTRUCTIONS) 

Open PowerShell in this repos folder and run:

```powershell
git submodule update --init --recursive
.\build-xbox.cmd
```

Other dependencies *should* download automatically into the `dependencies` folder inside this repository.
The first build can take a while. As of right now this does expect your HL2 and SDK2013 SinglPlayer installs to be in the default locations 

## Installing on Xbox

1. Start Xbox Developer Mode and open le Xbox Device Portal on your PC.
2. Install `build\uwp-hl2\dist\SourceHL2Uwp-x64.appx` from the Apps page.
3. Set the app type to **Game** (IMPORTANT, WILL RUN WORSE IF NOT SET TO THIS!!!!!) 
4. In the  Device Portal's File explorer, open the **LocalState** folder for HL2UWP.
5. Copy both `hl2` and `platform` folders from your own copy of Half-Life 2 into the `content` folder:

```text
LocalState/content/hl2/
LocalState/content/platform/
```

You may need to re-open the game after running it once. Performance is still a work in progress.

## Original readme below:

# Source Engine
[![GitHub Actions Status](https://github.com/nillerusr/source-engine/actions/workflows/build.yml/badge.svg)](https://github.com/nillerusr/source-engine/actions/workflows/build.yml) [![GitHub Actions Status](https://github.com/nillerusr/source-engine/actions/workflows/tests.yml/badge.svg)](https://github.com/nillerusr/source-engine/actions/workflows/tests.yml)
 Discord: [![Discord Server](https://img.shields.io/discord/672055862608658432.svg)](https://discord.gg/hZRB7WMgGw)
 

Information from [wikipedia](https://wikipedia.org/wiki/Source_(game_engine)):

Source is a 3D game engine developed by Valve.
It debuted as the successor to GoldSrc with Half-Life: Source in June 2004,
followed by Counter-Strike: Source and Half-Life 2 later that year.
Source does not have a concise version numbering scheme; instead, it was released in incremental versions

Source code is based on TF2 2018 leak. Don't use it for commercial purposes.

This project is using waf buildsystem. If you have waf-related questions look https://waf.io/book

# Features:
- Android, OSX, FreeBSD, Windows, Linux( glibc, musl ) support
- Arm support( except windows )
- 64bit support
- Modern toolchains support
- Fixed many undefined behaviours
- Touch support( even on windows/linux/osx )
- VTF 7.5 support
- PBR support
- bsp v19-v21 support( bsp v21 support is partial, portal 2 and csgo maps works fine )
- mdl v46-49 support
- Removed useless/unnecessary dependencies
- Achivement system working without steam
- Fixed many bugs
- Serverbrowser works without steam

# Current tasks
- Rewrite materialsystem for OpenGL render
- dxvk-native support
- Elbrus port
- Bink audio support( for video_bink )

# How to Build?
- [Building instructions(EN)](https://github.com/nillerusr/source-engine/wiki/Source-Engine-(EN))
- [Building instructions(RU)](https://github.com/nillerusr/source-engine/wiki/Source-Engine-(RU))

# Support me
BTC: `bc1qnjq92jj9uqjtafcx2zvnwd48q89hgtd6w8a6na`

ETH: `0x5d0D561146Ed758D266E59B56e85Af0b03ABAF46`

XMR: `48iXvX61MU24m5VGc77rXQYKmoww3dZh6hn7mEwDaLVTfGhyBKq2teoPpeBq6xvqj4itsGh6EzNTzBty6ZDDevApCFNpsJ`
