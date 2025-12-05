# md_tasks Plugin

GFM task list helpers for Micro. Active only in Markdown buffers.

## Features

### List continuation
Press Enter after a list item:

- Unordered lists keep the same marker (`-`, `*`, `+`).
- Ordered lists insert the next number (`1.` → `2.`).
- Task items insert a new unchecked task (`- [ ] `).
- Indentation is preserved.
- Pressing Enter on an empty item removes the dangling marker.

### Task toggling
`<Ctrl-E> mdTasksToggle` or `Alt-x` cycles the current line or every task in the selection:

- Three-state (default): `[ ]` → `[~]` → `[x]` → `[ ]`
- Two-state: set `inProgressMarker` to `""` to toggle `[ ]` ↔ `[x]`
- Other custom states such as `[c]`, `[-]`, `[w]`, or `[p]` toggle to `[ ]`

`inProgressMarker` must be empty or one printable ASCII character (not a space, `x`, `X`, `[`, or `]`). Invalid values show a warning and fall back to two-state behavior. When a done task (`[x]`/`[X]`) is toggled back to `[ ]`, a trailing `@done(...)` stamp is removed if `removeDoneStampOnUncheck` is enabled.

### Complete task
`<Ctrl-E> mdTasksComplete` or `Alt-c` marks the current line or every task in the selection as `[x]` and appends a trailing `@done(...)` timestamp:

- The timestamp is local time formatted by `doneStampFormat`.
- An existing trailing `@done(...)` is refreshed instead of duplicated.
- Non-task lines are skipped.

### Make task
`<Ctrl-E> mdTasksMakeTask` or `Alt-t` converts a list item that is not a task into an open task (`[ ]`):

- Empty list items (e.g., `- `) become `- [ ] `.
- List items with text (e.g., `- item`) become `- [ ] item`.
- Works on the current line or a selection.
- New tasks start as open and can be cycled with `mdTasksToggle`.


## Commands

| Command | Description |
| --- | --- |
| `mdTasksToggle` | Cycle tasks on the current line or selection. |
| `mdTasksComplete` | Mark tasks done and add/refresh a `@done(...)` timestamp. |
| `mdTasksMakeTask` | Convert a list item that is not a task into an open task (`[ ]`). |

## Options

Use `set` to change these global options:

| Option | Default | Purpose |
| --- | --- | --- |
| `md_tasks.inProgressMarker` | `"~"` | Empty string for two-state tasks; otherwise one printable ASCII character (not a space, `x`, `X`, `[`, or `]`) for three-state tasks. |
| `md_tasks.doneStampFormat` | `"%Y-%m-%d %H:%M"` | Lua `os.date` format for the local-time timestamp inside `@done(...)`. |
| `md_tasks.removeDoneStampOnUncheck` | `true` | Remove `@done(...)` when unchecking a done task. |
| `md_tasks.enableListContinuation` | `true` | Enable Enter-based list/task continuation. |
| `md_tasks.enableListCleanup` | `true` | Remove the marker when exiting an empty list item. |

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

## Supported syntax

- Unordered: `- [ ] task`, `* [~] task`, `+ [x] task`
- Ordered: `1. [ ] task`, `1) [x] task`
- Done states: `[x]` and `[X]`
- States other than `[ ]`, `[x]`/`[X]`, or the configured in-progress marker (for example `[c]`, `[-]`, `[w]`, `[p]`, `[d]`) toggle to `[ ]`.

## Conflicts

Other list-continuation or auto-pairing plugins may overlap with this plugin. Disable the overlapping behavior there, or set `md_tasks.enableListContinuation` to `false`.

## Troubleshooting

- Run Micro with `micro -debug file.md` and check `~/log.txt` for plugin errors.
- Ensure the plugin directory is `~/.config/micro/plug/md_tasks/` and `repo.json` `Name` is `md_tasks`.
