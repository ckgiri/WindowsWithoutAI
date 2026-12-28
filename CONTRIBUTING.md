# Contributing

`powershell -ExecutionPolicy Bypass -File tests\run.ps1` runs the tests. They work on a temporary registry key and change no Windows setting.

`tests\run.ps1 -Real` applies and undoes everything for real. Run it only in a virtual machine. CI runs it on every push.

- A new switch goes into `$script:Items` and needs a Microsoft page or an ADMX file as its source.
- Never rename or remove an `Id`. Undo files of earlier versions contain it.
- Do not delete system packages or change file permissions. Undo could not restore them.
- Keep the script in plain ASCII, or Windows PowerShell 5.1 misreads it.

For a release, change `$script:Version` and `CHANGELOG.md`, then push a tag such as `v1.0.1`.
