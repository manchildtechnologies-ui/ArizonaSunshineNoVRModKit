# Arizona Sunshine NoVR Mod Kit

A Windows installer and launcher for the original Steam version of Arizona Sunshine. It starts the game with `-NoVR`, provides an Xbox controller binding screen, and applies the included desktop-input, free-movement, aiming, and unlimited-ammo changes to the copy of the game you already own.

## What this repository contains

- Original launcher source and a reproducible Windows release build.
- The patch script used by the launcher.
- A Windows installer with an automatic uninstaller.
- No game EXEs, DLLs, game content, or Steam files.

## Install

1. Download `ArizonaSunshineNoVRModKit-Setup.exe` from the GitHub release.
2. Select the folder containing `ArizonaSunshine.exe` when asked. The usual location is `Steam\\steamapps\\common\\ArizonaSunshine`.
3. Start **Arizona Sunshine NoVR Mod Kit** from the Start menu or the new folder in the game directory.
4. Pick bindings, click **Save & Launch NoVR**, and leave the launcher minimized while playing if you want controller-to-mouse/key forwarding.

The installer saves the exact pre-install game DLL as `Assembly-CSharp.dll.NOVR_INSTALLER_ORIGINAL`. Uninstalling restores it automatically.

## Four-player base

This repository deliberately does not distribute any game DLL. If your own legally-created four-player base is already stored as:

`ArizonaSunshine_Data\\Managed\\Assembly-CSharp.dll.4PLAYER_BACKUP`

the launcher will build its NoVR changes from that file and retain your four-player base. Without that file, it builds from the installer's original-DLL backup and provides the NoVR/controller changes only.

Players in a private co-op session should use matching game builds.

## Uninstall

Use **Installed apps** in Windows and uninstall **Arizona Sunshine NoVR Mod Kit**. Close the game first. The uninstaller removes the Mod Kit folder and restores the DLL saved during installation.

## Build from source

Requirements: Windows, .NET 8 SDK, and Inno Setup 6.

```powershell
.\\build-release.ps1
```

The installer appears in `release`.

## Legal / safety notes

This is an unofficial local mod kit. Use it only with a copy of the game you own, in private testing with people who agree to use it. Back up your save data. Steam file verification removes modified game files; use the installer/uninstaller backups instead.
