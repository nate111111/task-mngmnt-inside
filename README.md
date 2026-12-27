# Task app for the closed network

A task manager (Vikunja 2.9.1) that Claude Code can read and update, a read-only Outlook connector, and skills for mail to tasks and a daily review. Windows 10 or 11, x64. No internet, no Docker, no admin rights.

Claude Code itself is not included. Use the one already inside. Obsidian is not included either.

## Install

1. Clone this repo.
2. In PowerShell, from the repo folder: `.\install.ps1`
3. Choose a password when asked.
4. Restart Claude Code and run `/mcp`. You should see `vikunja` and `outlook`.

If PowerShell refuses to run scripts, ask your IT team how scripts are approved. Do not turn the protection off yourself.

Open the task app at http://127.0.0.1:3456. It listens on your PC only.
After a restart, start it with `%LOCALAPPDATA%\TaskApp\start-tasks.ps1 web`.

Options: `-Port 3457`, `-SkipOutlook`, `-InstallDir D:\TaskApp`, `-Username name`.

## Try it

- "Make a project called Test and add a task for Thursday."
- "What is overdue?"
- "Turn my unread mail from the last two days into tasks."

## What you should know

- The Outlook connector needs classic desktop Outlook. The new Outlook does not work with it. It has no send, delete or move tools. Its one tool that saves a file to disk is blocked in your Claude settings.
- Claude cannot delete tasks. A delete request marks the task done.
- The connector's token is stored in your Claude settings in plain text. Do not share that file.
- Mail text goes to the model your Claude Code uses. Check that this is allowed for your mail.
- The connectors are small community projects. Their code is here; have someone read it before real use.
- `-Password` can be typed on the command line, but it is then kept in your PowerShell history.

## Remove

Stop `vikunja.exe`, delete `%LOCALAPPDATA%\TaskApp`, and run `claude mcp remove vikunja --scope user` and `claude mcp remove outlook --scope user`. Your tasks are in `TaskApp\data`.

## What was tested

See `docs/TESTED.md`.
