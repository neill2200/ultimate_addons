# Ultimate Addons



## Testing (applies to every addon)

- Source of truth: this workspace. Never edit files directly in the game folder.

- Game AddOns folder: C:\\Program Files (x86)\\World of Warcraft\\\_forever\_\\Interface\\AddOns

- After ANY change to an addon, ALWAYS copy that addon's folder to the game AddOns folder:

	`robocopy "<addon folder>" "C:\\Program Files (x86)\\World of Warcraft\\\_forever\_\\Interface\\AddOns\\<addon name>" /E`

- Never copy the releases folder.

- Confirm the copy worked before saying the task is done.

- Never update any existing zip files.