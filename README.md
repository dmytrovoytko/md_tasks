# md_tasks (Micro Plugin)

A focused Micro plugin for GFM task lists and Markdown list editing. It only activates in Markdown buffers.

## Features

- **Smart list continuation** — pressing Enter after a list item inserts the next marker, preserving indentation.
  - Unordered lists keep the same marker (`-`, `*`, `+`).
  - Ordered lists increment the number and keep the original delimiter (`.` or `)`).
  - Task items continue with a new unchecked `[ ]` task.
  - Pressing Enter on an empty item removes the dangling marker so you can exit the list.
- **Configurable task toggle** — current line or selection:
  - Three-state (default): `[ ]` → `[~]` → `[x]` → `[ ]`.
  - Two-state: set `inProgressMarker` to `""` to toggle `[ ]` ↔ `[x]`.
  - Other custom states such as `[c]`, `[-]`, `[w]`, or `[p]` toggle to `[ ]`.
  - `inProgressMarker` must be empty or one printable ASCII character (not a space, `x`, `X`, `[`, or `]`). Invalid values show a warning and fall back to two-state behavior.
  - Completed tasks lose an existing trailing `@done(...)` stamp when toggled back to `[ ]` (configurable).
  - Default keybinding: `Alt-x`.
- **Complete task** — current line or selection:
  - Marks tasks as `[x]` and appends a trailing `@done(...)` timestamp.
  - Uses local time formatted by `doneStampFormat`.
  - Refreshes an existing trailing `@done(...)` instead of adding a duplicate.
  - Non-task lines are skipped.
  - Default keybinding: `Alt-c`.
- **Make task** — current line or selection:
  - Converts a list item that is not a task into an open task (`[ ]`).
  - For empty list items (e.g., `- `), adds `[ ] ` (e.g., `- [ ] `).
  - For list items with text (e.g., `- item`), prepends `[ ]` (e.g., `- [ ] item`).
  - Works on the current line or a selection.
  - Default keybinding: `Alt-t`.


## Installation

```sh
mkdir -p ~/.config/micro/plug/md_tasks/help
cp md_tasks.lua ~/.config/micro/plug/md_tasks/
cp repo.json ~/.config/micro/plug/md_tasks/
cp help/md_tasks.md ~/.config/micro/plug/md_tasks/help/
```

Restart Micro or run `Ctrl-E` → `reload`.

## Commands

| Command | Description |
| --- | --- |
| `mdTasksToggle` | Cycles the task on the current line or every task in the selection. |
| `mdTasksComplete` | Marks tasks done and adds/refreshes a `@done(...)` timestamp. |
| `mdTasksMakeTask` | Converts a list item that is not a task into an open task (`[ ]`). |

## Options

All options are global and are set with `set` or configured in `settings.json`.

| Option | Default | Purpose |
| --- | --- | --- |
| `inProgressMarker` | `"~"` | Empty string for two-state `[ ]` ↔ `[x]`; otherwise one printable ASCII character (not a space, `x`, `X`, `[`, or `]`) for three-state tasks. |
| `doneStampFormat` | `"%Y-%m-%d %H:%M"` | Lua `os.date` format for the local-time timestamp inside `@done(...)`. |
| `removeDoneStampOnUncheck` | `true` | Removes a trailing `@done(...)` when a done task is toggled back to `[ ]`. |
| `enableListContinuation` | `true` | Enables automatic list/task continuation on Enter. |
| `enableListCleanup` | `true` | Removes the marker when Enter is pressed on an empty list item. |

Examples:

```
set md_tasks.inProgressMarker "/"
set md_tasks.doneStampFormat "%Y-%m-%d %H:%M"
set md_tasks.removeDoneStampOnUncheck false
```

For classic two-state tasks:

```
set md_tasks.inProgressMarker ""
```

Date-only completion timestamps:

```
set md_tasks.doneStampFormat "%Y-%m-%d"
```

## Task syntax

- Unordered: `- [ ] task`, `* [~] task`, `+ [x] task`
- Ordered: `1. [ ] task`, `1) [x] task`
- Done states: `[x]` and `[X]`
- States other than `[ ]`, `[x]`/`[X]`, or the configured in-progress marker (for example `[c]`, `[-]`, `[w]`, `[p]`, `[d]`) toggle to `[ ]`.

Blockquote-prefixed tasks (`> - [ ] ...`) and list renumbering after indentation are not handled in this version.

## Conflicts

Other plugins that also handle list continuation or auto-pairing can overlap with this one. If you see duplicated markers or unexpected Enter behavior, disable the other plugin's list handling or set `md_tasks.enableListContinuation` to `false`.

## Access help in Micro

```
<Ctrl-E> help md_tasks
```
