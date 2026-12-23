# MacroIconSearch

A World of Warcraft: Forever addon that adds an **Icon Search** panel beside the macro icon picker, so you don't have to scroll the whole icon grid.

## Features

- **Icon ID or name box:** type a file ID (`134400`) or an icon file name (`inv_misc_questionmark`), then press Enter or click **Use**.
- **Search:** type 2 or more letters. Results show, in order:
  1. Spells you know
  2. Items in your bags or equipped
  3. Game icons whose file name matches (e.g. `fire`, `sword`, `frost`)

  Several words must all match (`fire bolt`). Scroll with the mouse wheel; up to 600 results.
- **Hover** a result to see its name and icon ID. Click it to make it the selected icon, then click **Okay** as usual.
- **Selected icon ID** is shown for whichever icon is selected, including ones picked in Blizzard's own grid.

The addon only sets the selected icon in Blizzard's macro popup. Blizzard's own **Okay** button saves the macro.

## Installation

- **With [WowUp](https://wowup.io):** choose **Get Addons**, then **Install from URL**, and paste `https://github.com/tigertom00/MacroIconSearch`. WowUp then keeps it up to date.
- **By hand:** download the zip of the [latest release](https://github.com/tigertom00/MacroIconSearch/releases/latest) and unpack it in `World of Warcraft/_forever_/Interface/AddOns/`.

Restart the game if it's running, as it only finds new addons when it starts.

## Icon name data

`IconNames.lua` lists the file ID and name of every `interface/icons/*.blp` in the [wowdev community listfile](https://github.com/wowdev/wow-listfile). To regenerate it:

```sh
curl -L -o community-listfile.csv https://github.com/wowdev/wow-listfile/releases/latest/download/community-listfile.csv
python3 tools/build_icons.py community-listfile.csv IconNames.lua
```
