# WindowsWithoutAI

Turns off Copilot, Recall and the other AI features in Windows 11, with a preview and undo.

[![CI](https://github.com/ckgiri/WindowsWithoutAI/actions/workflows/ci.yml/badge.svg)](https://github.com/ckgiri/WindowsWithoutAI/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-green.svg)](LICENSE)

- **It uses Microsoft's own switches.** They are the same settings that companies use on their PCs. It deletes no Windows system files, so Windows Update, File Explorer, `sfc` and `dism` have nothing to repair.
- **Undo is always on.** It saves each old value before it changes it. [Two things](#limits) cannot come back completely.
- **You can look first.** The preview lists every change and makes none.
- **You can keep it off.** If an update turns something back on, the next sign-in turns it off again.
- **It is one readable file.** It works in Windows PowerShell 5.1 and PowerShell 7.

## Use

1. Right-click the Start button and choose **Terminal (Admin)**.
2. Paste these two lines:

```powershell
irm https://github.com/ckgiri/WindowsWithoutAI/releases/latest/download/WindowsWithoutAI.ps1 -OutFile "$HOME\Downloads\WindowsWithoutAI.ps1"
powershell -ExecutionPolicy Bypass -File "$HOME\Downloads\WindowsWithoutAI.ps1"
```

3. Pick a number from the menu.
4. Restart the PC.

To put everything back, run the second line again and choose **Undo**.

## What it turns off

| Group | What it blocks | Good to know |
| --- | --- | --- |
| `copilot` | The Copilot app and the older Copilot in Windows | Removes the app for all accounts. Undo installs it for one account only. |
| `recall` | Recall and its screen snapshots | **Windows deletes saved snapshots. Undo cannot bring them back.** |
| `clicktodo` | Click to Do | Microsoft lists this switch for Windows Insider Preview builds. |
| `paint` | Cocreator, generative fill and Image Creator | |
| `notepad` | Writing tools | |
| `settings` | The AI agent in Settings search | Microsoft lists this switch for Windows Insider Preview builds. |
| `apps` | Apps that use the AI models in Windows | |
| `edge` | Copilot, AI writing, AI themes, AI functions for websites and the AI model download | Hides the whole sidebar. Edge says it is "managed by your organization". |
| `office` | Office features that analyze your documents, which can include Copilot | **Not included by default**, because it also turns off Designer, Translator, text predictions and automatic alt text. |

## Limits

- **Undo has two limits.** It cannot bring back Recall snapshots that Windows deleted. It installs the Copilot app only for the account that runs it, so other and new accounts need the [Microsoft Store](https://apps.microsoft.com/detail/9NHT9RB2F4HD).
- **Windows Home:** Microsoft supports the switches for Recall, Click to Do and Paint on Pro or higher. Home may ignore them. The script marks them. On Home, it also turns off the Recall feature itself, which does not depend on the edition.
- **Click to Do and Settings search:** Microsoft lists both switches for Windows Insider Preview builds, and Settings search only for Enterprise and Education. Normal builds may ignore them.
- **Copilot in Office:** The `office` switch may not turn off all of Copilot. Word, Excel and PowerPoint also have an **Enable Copilot** checkbox in their options.
- **Edge with a personal Microsoft account:** Microsoft says that all Edge switches except the model download skip a profile that is signed in with a personal account. Turn Copilot off in the Edge settings there.
- **"Blocked" means that the switch is set.** The script cannot see whether an app obeys it.
- **AI system files stay on the disk.** This script turns features off and does not free disk space.

## Options

```powershell
.\WindowsWithoutAI.ps1 -Status                       # what is blocked now
.\WindowsWithoutAI.ps1 -Apply -Preview               # list the changes, make none
.\WindowsWithoutAI.ps1 -Apply                        # turn AI off
.\WindowsWithoutAI.ps1 -Apply -Skip edge             # all but Edge
.\WindowsWithoutAI.ps1 -Apply -Only copilot,recall   # these two only
.\WindowsWithoutAI.ps1 -Apply -KeepOff               # check again after each sign-in
.\WindowsWithoutAI.ps1 -Undo                         # put everything back
.\WindowsWithoutAI.ps1 -Undo -Only paint             # put back one group
```

`-Yes` skips the question, for use in other scripts. The exit code is 1 if a change failed. `-Status` and `-Preview` need no administrator rights.

## Questions

**Does it make the PC faster?** Do not expect much. It stops some AI features from running, and nobody has measured the difference yet.

**Does it send data?** No. Only undo uses the internet, to install the Copilot app again.

**Where does it save the old values?** In `C:\Program Files\WindowsWithoutAI\undo.json`. Do not delete this file if you want to undo.

**What if I changed a setting myself afterwards?** Undo leaves it alone and tells you.

## Sources

- [Windows AI policies](https://learn.microsoft.com/windows/client-management/mdm/policy-csp-windowsai)
- [Recall](https://learn.microsoft.com/windows/client-management/manage-recall), [Copilot](https://learn.microsoft.com/windows/client-management/manage-windows-copilot) and [Notepad](https://learn.microsoft.com/windows/client-management/manage-notepad)
- [Microsoft Edge policies](https://learn.microsoft.com/deployedge/microsoft-edge-policies)
- [Office privacy controls](https://learn.microsoft.com/microsoft-365-apps/privacy/manage-privacy-controls)
- App access to AI models: `AppPrivacy.admx` in `C:\Windows\PolicyDefinitions`

Not affiliated with Microsoft. Windows, Copilot and Recall are names of Microsoft products.
