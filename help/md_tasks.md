# md_tasks Plugin

GFM task list helpers for Micro. Active in Markdown buffers, including buffers whose filetype is manually set to Markdown.

## Features

### List continuation
Press Enter after a list item:

- Unordered lists keep the same marker (`-`, `*`, `+`).
- Ordered lists insert the next number (`1.` → `2.`).
- Task items insert a new unchecked task (`- [ ] `).
- Indentation is preserved.
- Pressing Enter on an empty item removes the dangling marker.

### Task toggling
`Alt-x` cycles the current line or every task in the selection:

- Two-state (default): `[ ]` ↔ `[x]`.
- Three-state: set `inProgressMarker` to `"/"` to toggle `[ ]` → `[/]` → `[x]` → `[ ]`.
- Other custom states such as `[c]`, `[-]`, `[w]`, or `[p]` toggle to `[ ]`.

`inProgressMarker` must be empty or one printable ASCII character (not a space, `x`, `X`, `[`, or `]`). Invalid values show a warning and fall back to two-state behavior. When a done task (`[x]`/`[X]`) is toggled back to `[ ]`, a trailing `@done(...)` stamp is removed if `removeDoneStampOnUncheck` is enabled.

### Complete task
`Alt-c` marks the current line or every task in the selection as `[x]` and appends a trailing `@done(...)` timestamp:

- The timestamp is local time formatted by `doneStampFormat`.
- An existing trailing `@done(...)` is refreshed instead of duplicated.
- Non-task lines are skipped.

### Make task
`Alt-t` converts a list item that is not a task into an open task (`[ ]`):

- Empty list items (e.g., `- `) become `- [ ] `.
- List items with text (e.g., `- item`) become `- [ ] item`.
- Works on the current line or a selection.
- New tasks start as open and can be cycled with `Alt-x`.

### Smart indent/outdent
`Tab` / `Shift-Tab` (alternative: `Alt+]` / `Alt+[`) on list or task lines:

- Indents/unindents the line preserving list/task structure.
- Works on current line or selection.
- Uses buffer's `tabstospaces`/`tabsize` settings.
- Ordered lists: indentation only, no renumbering.
- Unindent stops at zero indent level.
- On non-list text or selections, `Tab`/`Shift-Tab` are processed by standard Micro autocomplete/indent/outdent handling.
- Disable by running `set md_tasks.enableSmartIndent false` if another plugin also handles `Tab`/`Shift-Tab` or list indentation and you see duplicate indentation or competing list behavior. When disabled, `Tab`/`Shift-Tab` are processed by standard Micro behavior.

### Join list items
`Alt-j` joins the current list/task item with the following consecutive list/task item(s):

- Keeps the first item's marker and task state.
- Removes subsequent markers, task checkboxes, and indentation.
- Joins item bodies with a single space.
- Stops at the first non-list or blank line.
- With a selection, joins selected consecutive list items into the first selected line.
- Moves the cursor to the end of the joined line.
- Multi-line selection joins are applied as one undo step.
- Ordered-list renumbering after joining is not performed in this version.

Example:
  - [ ] one
  - [ ] two

becomes:
  - [ ] one two

### Wiki links
`F12` on `[[wiki link]]`:

- Opens linked file in split (mode via `md_tasks.linkOpenMode` option: `tab`/`hsplit`/`vsplit`/`disabled`)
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

## Undo behavior

Multi-line actions (toggle, complete, make task, indent/outdent, and join) are applied as a single undo step, so `Ctrl-Z` restores the whole selection at once.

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

## Options

Use `set` to change these global options:

| Option | Default | Purpose |
| --- | --- | --- |
| `md_tasks.inProgressMarker` | `""` | Empty string for two-state `[ ]` ↔ `[x]`; otherwise one printable ASCII character (not a space, `x`, `X`, `[`, or `]`) for three-state tasks. |
| `md_tasks.doneStampFormat` | `"%Y-%m-%d %H:%M"` | Lua `os.date` format for the local-time timestamp inside `@done(...)`. |
| `md_tasks.removeDoneStampOnUncheck` | `true` | Remove `@done(...)` when unchecking a done task. |
| `md_tasks.enableListContinuation` | `true` | Enable Enter-based list/task continuation. |
| `md_tasks.enableListCleanup` | `true` | Remove the marker when exiting an empty list item. |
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

## Supported task syntax

- Ordered: `1. [ ] task`, `1) [x] task`
- Unordered: `- [ ] task`, `* [/] task`, `+ [x] task`
- Done states: `[x]` and `[X]`
- States other than `[ ]`, `[x]`/`[X]`, or the configured in-progress marker (for example `[c]`, `[-]`, `[w]`, `[p]`, `[d]`) toggle to `[ ]`.

## Conflicts

Other list-continuation or auto-pairing plugins may overlap with this plugin. Disable the overlapping behavior there, or set `md_tasks.enableListContinuation` to `false`.

## Troubleshooting

- Run Micro with `micro -debug file.md` and check `./log.txt` for plugin errors.
- Ensure the plugin directory is `~/.config/micro/plug/md_tasks/` and `repo.json` `Name` is `md_tasks`.
