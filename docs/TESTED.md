# What was tested (27 Dec 2026)

Passed:

- On Linux with the network cut off: Vikunja 2.9.1 starts, the user and token are made, and the connector creates a project and a task, lists and completes it. No connection went anywhere but the PC itself.
- On a GitHub Windows Server machine with Windows PowerShell 5.1: `install.ps1` from a fresh clone, all file checksums, Claude Code 2.1.358 accepts both connectors, the task connector creates, lists and completes a Hebrew task, the Outlook connector starts and lists its 8 tools, and a second install run keeps existing skills.

Not tested:

- Reading real mail. The test machine had no Outlook.
- Windows 10 or 11 desktop, and a Windows PC with no internet (the test machine had internet).
- Claude Code inside, with your internal model, choosing and using these tools.
- The third-party skills.

First inside test: run `.\install.ps1`, then `/mcp`, then ask Claude to add one task and to list your unread mail.
