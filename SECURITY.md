# Security

The script runs as administrator. It keeps the undo file and the copy for the sign-in check in `C:\Program Files\WindowsWithoutAI`, where only administrators can write. Undo takes registry paths from the script and never from the undo file.

Please report vulnerabilities through [GitHub's private vulnerability reporting](https://github.com/ckgiri/WindowsWithoutAI/security/advisories/new), and not in a public issue.
