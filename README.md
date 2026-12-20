# WTTG3 Site Tracker

A mod for *Welcome to the Game III* that shows which in-game websites are open, which are closed, and how long until that changes. It reads your current run directly from the game.

![The tracker, the VirtMesh page, the settings and the notifications, with example data](docs/preview.png)

## What it does

- Counts down to when each site opens or closes, for the wiki you're on
- Shows your VirtMesh computers, what they mine, and how long you can stay connected
- Tells you when another player in your run finds a key, gets a hacker or a backdoor hack, or can send a hitman
- Turns down the hacks and jumpscares if they're too loud
- Adds Voodoo, a contact who hacks and kills for you if you win his bets on the slots, once you've found a key (optional)
- Has its own look, sound and volume settings
- Gives Tucker a different song, made by a friend

## Install

1. Close the game.
2. [Download the ZIP](https://github.com/cruceanucristian3004/wttg3-mod/archive/refs/heads/main.zip), then right-click it and choose **Extract All**.
3. Open the extracted folder and run **Install.bat**. Wait for the green "Done!" message.

The installer finds the game through Steam, or asks for its folder. It checks that your game version is supported before changing anything. The mod loader (UE4SS) is included.

## Update

Close the game and run **Update.bat**. It downloads the newest version from this page and installs it. Your settings are kept, and you don't need git.

## Use

| Key | What it does |
|---|---|
| **F8** | Open or close the tracker, while you're using the in-game computer |
| **F7** | Switch between the sites and the VirtMesh computers |
| **F9** | Open the settings |

[INSTRUCTIONS.txt](INSTRUCTIONS.txt) has the details and help if something doesn't work.

## Good to know

- The mod has hidden surprises that can affect your save, and one can end your run. You can turn them off in the settings. The source code gives them away.
- Back up your saves before using mods.
- A game update can stop the mod from working until it's updated.

## Uninstall

Close the game and run **Uninstall.bat**.

## Credits

- [UE4SS](https://github.com/UE4SS-RE/RE-UE4SS), the mod loader, by the UE4SS team ([MIT License](files/ue4ss-loader/ue4ss/LICENSE))
- [WTTG3 Patch](https://www.nexusmods.com/welcometothegame3/mods/4), by the WTTG3_Patch contributors ([MIT License](files/patch/LICENSE.txt))
- Mining rates for computers that aren't mining: [NeonLightsMedia's guide](https://www.neonlightsmedia.com/blog/welcome-to-the-game-3-websites-availability-guide)

This is an unofficial fan mod, not connected to the makers of the game.