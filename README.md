# Metro Exodus: "flashlight won't charge" fix

A save file patcher to fix the "flashlight no longer charging" bug some players encounter in Metro Exodus's later sections.

*Something that 4A Games should have patched with the release of the Enhanced Edition.*

**Repairs your existing saves, so you keep your progress.** Nothing to install, just Windows.

Is your flashlight dead for good, cranking the charger does nothing, and only the lighter works? This is for you.

## How to use it
1. Close the game.
2. [**Download the ZIP**](https://github.com/kwilfert/metro-exodus-flashlight-fix/archive/refs/heads/main.zip), right-click it and choose **Extract All**.
3. Double-click **Fix my saves.bat**.
4. It lists your saves and asks before changing anything. Type `Y` and press Enter.
5. Start the game and press **Continue**. If Steam reports a cloud conflict, keep the **local** files.

- **Windows shows a warning?** That's normal for small downloaded scripts. Both files are plain text, so you can open them in Notepad and read them first.
- **Saves not found?** Drag your save folder onto `Fix my saves.bat`.

## Undo
The originals are copied to `Saved Games\Metro Exodus power fix backup (date)`.
Close the game and copy what's inside back into `Saved Games\Metro Exodus`.

## Before you use it
- Confirmed in game on **one** playthrough so far: Enhanced Edition, Steam, Windows 11, Dead City. Other versions are untested.
- Don't use it while the story has cut your power on purpose (such as in the radiation at the Taiga dam). It can't tell the difference.
- It skips any file it doesn't fully recognise.

Did it work for you, or not? Please open an [issue](https://github.com/kwilfert/metro-exodus-flashlight-fix/issues) with your game version and chapter.

## What's actually wrong
The battery isn't empty. Every powered device in the save has a `force_power_off` switch. The game turns it on to cut your power, and in broken saves it is never turned off again. Flashlight, charger, night vision and map tablet are all stuck, and later chapters inherit it.

**Likely trigger:** the radiation zone at the Taiga dam, where green particles appear and the game forces your power off. The save studied fits this: its Taiga chapter save is healthy, the Autumn one is already stuck, and the player saw the power go at that spot. Another player [reported the same place in 2021](https://steamcommunity.com/app/1449560/discussions/0/3148556875501851432/?ctp=13). Why the game sometimes fails to turn the power back on is still unknown.

The tool turns that switch off, fills the battery and updates the save's checksum. Position, gear and ammo stay as they are.

---
Unofficial fan fix, not affiliated with 4A Games or Deep Silver. Use at your own risk.
