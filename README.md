# Markdown tasks (Micro text editor plugin)

A focused Micro plugin for GFM task lists and Markdown list editing. It activates in Markdown buffers, including buffers whose filetype is manually set to Markdown.

![Quick Demo](help/demo.gif)

## Features

- **Smart list continuation** - pressing Enter after a list item inserts the next marker, preserving indentation.
  - Unordered lists keep the same marker (`-`, `*`, `+`).
  - Ordered lists increment the number and keep the original delimiter (`.` or `)`).
  - Task items continue with a new unchecked `[ ]` task.
  - Pressing Enter on an empty item removes the dangling marker so you can exit the list.
- **Configurable task toggle** - current line or selection:
  - Two-state (default): `[ ]` ↔ `[x]`.
  - Three-state: set `inProgressMarker` to `"/"` to toggle `[ ]` → `[/]` → `[x]` → `[ ]`.
  - Other custom states such as `[c]`, `[-]`, `[w]`, or `[p]` toggle to `[ ]`.
  - `inProgressMarker` must be empty or one printable ASCII character (not a space, `x`, `X`, `[`, or `]`). Invalid values show a warning and fall back to two-state behavior.
  - Completed tasks lose an existing trailing `@done(...)` stamp when toggled back to `[ ]` (configurable).
  - Multi-line selection edits are applied as one undo step.
  - Default keybinding: `Alt-x`.
- **Complete task** - current line or selection:
  - Marks tasks as `[x]` and appends a trailing `@done(...)` timestamp.
  - Uses local time formatted by `doneStampFormat`.
  - Refreshes an existing trailing `@done(...)` instead of adding a duplicate.
  - Non-task lines are skipped.
  - Multi-line selection edits are applied as one undo step.
  - Default keybinding: `Alt-c`.
- **Make task** - current line or selection:
  - Converts a list item that is not a task into an open task (`[ ]`).
  - For empty list items (e.g., `- `), adds `[ ] ` (e.g., `- [ ] `).
  - For list items with text (e.g., `- item`), prepends `[ ]` (e.g., `- [ ] item`).
  - Works on the current line or a selection.
  - Multi-line selection edits are applied as one undo step.
  - Default keybinding: `Alt-t`.
- **Smart indent/outdent** - current line or selection:
  - Indents/unindents list and task lines, preserving list structure.
  - Uses buffer's `tabstospaces`/`tabsize` settings.
  - Ordered lists: indentation only, no renumbering.
  - Unindent stops at zero.
  - Multi-line selection edits are applied as one undo step.
  - Default keybindings: `Tab`/`Shift-Tab` (or you may prefer `Alt+]`/`Alt+[`).
  - On non-list text or selections, `Tab`/`Shift-Tab` are processed by standard Micro autocomplete/indent/outdent handling.
  - Disable by running `set md_tasks.enableSmartIndent false` if another plugin also handles `Tab`/`Shift-Tab` or list indentation and you see duplicate indentation or competing list behavior. When disabled, `Tab`/`Shift-Tab` are processed by standard Micro behavior.
- **Join list items** - current line or selection:
  - Joins consecutive list/task items into one line.
  - Keeps the first item's marker and task state; removes subsequent markers, task checkboxes, and indentation.
  - Joins item bodies with a single space.
  - Stops at the first non-list or blank line.
  - With a selection, joins selected consecutive list items into the first selected line.
  - Moves the cursor to the end of the joined line.
  - Multi-line selection joins are applied as one undo step.
  - Ordered-list renumbering is not performed after joining in this version.
  - Default keybinding: `Alt-j`.
- **Wiki links** - Open `[[wiki link]]`:
  - Opens link in split (configurable: `tab`/`hsplit`/`vsplit`/`disabled`)
  - Works when the cursor is anywhere inside `[[` `]]`, including on the brackets.
  - Multiple links on one line are supported.
  - `.md` is appended when the link has no extension or only a numeric suffix (e.g. `v1.2` becomes `v1.2.md`).
  - If the linked file does not exist, a warning is shown and an empty buffer is opened so you can create it.
  - Filenames may contain internal spaces and relative subdirectories; `..` path segments are allowed, but bare `.`/`..` links are rejected.
  - Parentheses, braces, `#`, and `~` are allowed.
  - Absolute links (`/...`, `~/...`, `C:\...`) and links ending in `/` are rejected.
  - Path segments may not start with `-`, space or tab, nor end with space or tab.
  - These characters are rejected: `*`, `?`, `$`, `&`, `:`, `;`, `|`, `<`, `>`, `[`, `]`, backtick, `'`, `"`, `\`, and tab.
  - Invalid links show an error and are not opened.
  - Configure with `md_tasks.linkOpenMode`
  - Default keybinding: `F12`.

## Installation

You can simply `git clone` it to your Micro plug directory
```sh
git clone https://github.com/dmytrovoytko/md_tasks ~/.config/micro/plug/md_tasks
```

Then restart Micro or run `Ctrl-E` → `reload`.

Alternatively you can add this repo using **pluginrepos** option:
```json
{
  "pluginrepos": [
      "https://raw.githubusercontent.com/dmytrovoytko/md_tasks/main/repo.json"
  ]
}
```

Or by using the [unofficial-plugin-channel](https://github.com/Neko-Box-Coder/unofficial-plugin-channel):
```json
"pluginchannels": [
    "https://raw.githubusercontent.com/micro-editor/plugin-channel/master/channel.json",
    "https://raw.githubusercontent.com/Neko-Box-Coder/unofficial-plugin-channel/main/channel.json"
]
```

then restart Micro, press `Ctrl-E` and run this (and restart Micro afterwards):
```
> plugin install md_tasks
```

## Keybindings

All features are bound directly as Lua functions (no command palette entries):

| Key | Function | Description |
| --- | --- | --- |
| `Alt-x` | `md_tasks.toggleTask` | Cycle task state: `[ ]` ↔ `[x]` by default, or `[ ]` → `[/]` → `[x]` → `[ ]` with three-state |
| `Alt-c` | `md_tasks.completeTask` | Mark task done with `@done(...)` timestamp |
| `Alt-t` | `md_tasks.makeTask` | Convert list item to task (`[ ]`) |
| `Alt-j` | `md_tasks.joinListItems` | Join current/selected list/task items into one line |
| `F12` | `md_tasks.openLink` | Open `[[wiki link]]` in split |
| `Tab` | `md_tasks.indentLine` | Indent list/task line; otherwise standard Micro Tab behavior |
| `Shift-Tab` (`Backtab`) | `md_tasks.outdentLine` | Outdent list/task line; otherwise standard Micro Shift-Tab behavior |

`Tab` and `Shift-Tab` are bound as action chains. Micro names the Shift-Tab key event `Backtab`, so the outdent binding uses that name:
`lua:md_tasks.indentLine|Autocomplete|IndentSelection|InsertTab` and
`lua:md_tasks.outdentLine|CycleAutocompleteBack|OutdentSelection|OutdentLine`.
The plugin action runs first; if it does not handle the line or selection,
Standard Micro behavior runs next. If you rebind these keys yourself, keep the fallback actions after `|` to preserve standard Tab behavior.

Alternative keybindings (not bound by default, you can add to your keybindings):
- `Alt+]` - Indent (alternative to `Tab`)
- `Alt+[` - Outdent (alternative to `Shift-Tab`)

You can rebind any function via Micro's keybindings, e.g.:
```
bind Alt-] "lua:md_tasks.indentLine"
```

To disable smart indent/outdent while keeping standard Micro Tab behavior, set `enableSmartIndent` to `false`. To change the keys, rebind `Tab`/`Backtab` and keep the fallback actions after `|`.

## Undo behavior

Multi-line actions (toggle, complete, make task, indent/outdent, and join) are applied as a single undo step, so `Ctrl-Z` restores the whole selection at once.

## Options

All options are global and are set with `set` or configured in `settings.json`.

| Option | Default | Purpose |
| --- | --- | --- |
| `md_tasks.inProgressMarker` | `""` | Empty string for two-state `[ ]` ↔ `[x]`; otherwise one printable ASCII character (not a space, `x`, `X`, `[`, or `]`) for three-state tasks. |
| `md_tasks.doneStampFormat` | `"%Y-%m-%d %H:%M"` | Lua `os.date` format for the local-time timestamp inside `@done(...)`. |
| `md_tasks.removeDoneStampOnUncheck` | `true` | Removes a trailing `@done(...)` when a done task is toggled back to `[ ]`. |
| `md_tasks.enableListContinuation` | `true` | Enables automatic list/task continuation on Enter. |
| `md_tasks.enableListCleanup` | `true` | Removes the marker when Enter is pressed on an empty list item. |
| `md_tasks.enableSmartIndent` | `true` | Enables smart indent/outdent for list/task lines. When disabled, `Tab`/`Shift-Tab` are processed by standard Micro behavior. |
| `md_tasks.linkOpenMode` | `"vsplit"` | How to open wiki links: `tab`, `hsplit`, `vsplit`, or `disabled`. |

Examples:

```
set md_tasks.doneStampFormat "%Y-%m-%d %H:%M"
set md_tasks.removeDoneStampOnUncheck false
```

For classic two-state tasks (default):

```
set md_tasks.inProgressMarker ""
```

Enable three-state tasks with `[/]`:

```
set md_tasks.inProgressMarker "/"
```

Date-only completion timestamps:

```
set md_tasks.doneStampFormat "%Y-%m-%d"
```

## Task syntax

- Unordered: `- [ ] task`, `* [/] task`, `+ [x] task`
- Ordered: `1. [ ] task`, `1) [x] task`
- Done states: `[x]` and `[X]`
- States other than `[ ]`, `[x]`/`[X]`, or the configured in-progress marker (for example `[c]`, `[-]`, `[w]`, `[p]`, `[d]`) toggle to `[ ]`.

Blockquote-prefixed tasks (`> - [ ] ...`) and list renumbering after indentation are not handled in this version.

## Default keybindings:
- `Alt-x` - Toggle task
- `Alt-c` - Complete task
- `Alt-t` - Make list item a task
- `Alt-j` - Join list/task items
- `F12` - Open wiki link
- `Tab` / `Shift-Tab` (`Backtab`) - Indent/outdent list lines; standard Tab behavior elsewhere
- `Alt+]` / `Alt+[` - Alternative indent/outdent (not bound by default)

## Conflicts

Other plugins that also handle list continuation or auto-pairing can overlap with this one. If you see duplicated markers or unexpected Enter behavior, disable the other plugin's list handling or set `md_tasks.enableListContinuation` to `false`.

## Access help in Micro

```
<Ctrl-E> help md_tasks
```
