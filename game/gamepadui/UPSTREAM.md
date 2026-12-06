Imported from https://github.com/misyltoad/HL2-GamepadUI
at commit 866232f82de9454479c277491fd310e06ccbaa52 (MIT; see LICENSE).

Source files are built locally for x64 UWP. No upstream desktop DLLs are used.
Runtime resources are staged from the separately downloaded repository under
C:/sdk2013/XBOXDEV/HL2-GamepadUI/game/mod_hl2.

Local changes: Waf target, local definition for Panel's sibling-message template,
and UTF-8 conversion byte/character count compatibility with this engine branch.
The main menu resource adds Console in both the title and pause menus.
The main menu scheme raises the logo to allow space for that extra entry.
