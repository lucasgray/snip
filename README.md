# Snip

Screenshot, mark up, and send to a Claude Code session on this Mac.

- `Sources/`: the menu bar app (capture, markup, session picker)
- `mod/`: the Claude Code plugin that receives snips inside each session

The app writes the image to `~/.claude/snip/shots` and a message to `~/.claude/snip/inbox/<session id>`. The plugin checks that inbox every second and submits the note and image path as a prompt. If no plugin picks it up, the app copies the prompt to the clipboard. Images are deleted after 14 days.

## Install

Needs macOS 14 or later, Xcode, and Claude Code. From the cloned folder:

    ./install.sh
    claude plugin marketplace add "$PWD"
    claude plugin install snip@snip

macOS asks for Screen Recording access on the first snip. Allow it, then reopen Snip. Sessions that were already open need a restart to load the plugin.

To use ⌘⇧4, first turn off "Save picture of selected area as a file" in System Settings → Keyboard → Keyboard Shortcuts → Screenshots. Otherwise macOS keeps that shortcut.

`install.sh` signs with your Apple Development certificate. Without one, run `SNIP_SIGN_IDENTITY=- ./install.sh`; macOS will then ask for Screen Recording again after each rebuild.

Snip reads the session records Claude Code and the Claude desktop app keep on disk. Those formats are not documented, so an update can break the session list.

## Keys

| Where | Key | Does |
| --- | --- | --- |
| Anywhere | ⌘⇧4, ⌥⇧4, ⌥⇧S, or click the scissors in the menu bar | Take a snip (Space switches to whole windows) |
| Image | A, T, S, B | Arrow, text bubble, strikeout, box |
| Text bubble | Return / ⇧Return | Finish / new line (long lines wrap; the image grows if a bubble needs room) |
| Image | Drag a mark | Move it (grab a box by its outline) |
| Image | Drag a handle | Re-point a bubble or arrow, resize a box or strikeout, change a bubble's width |
| Image | 1 to 9 | Pick a color; the first one is the default |
| Colors | Double-click, right-click, + | Change a color; make default or remove; add one |
| Image | ⌘Z / ⇧⌘Z | Undo / redo |
| Editor | ⌃C (or ⌘C from the image) | Copy the marked-up image |
| Image | Return | Go to the note |
| Note | Return / ⇧Return | Send / new line |
| Editor | ⌘↑ ⌘↓, ⌘K | Change session, search sessions |
| Editor | ⌘Return | Send |
| Image | Esc | Close |
