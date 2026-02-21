-- md_tasks: GFM task list helpers for Micro
-- Implements a shared task/list parser, smart list continuation,
-- configurable two/three-state toggling, and @done completion stamps.

VERSION = "0.3.1" -- to show plugin version in `micro -plugin list`

local micro = import("micro")
local buffer = import("micro/buffer")
local config = import("micro/config")
local filepath = import("path/filepath")
local go_os = import("os")

local pluginName = "md_tasks"

local defaultOptions = {
    inProgressMarker = "",
    doneStampFormat = "%Y-%m-%d %H:%M",
    removeDoneStampOnUncheck = true,
    enableSmartIndent = true,
    enableListContinuation = true,
    enableListCleanup = true,
    linkOpenMode = "vsplit",
}

local booleanOptions = {
    removeDoneStampOnUncheck = true,
    enableSmartIndent = true,
    enableListContinuation = true,
    enableListCleanup = true,
}

local warnings = {}

-----------------
-- Common helpers

local function dbgLog(msg)
    micro.Log(string.format("[%s] %s", pluginName, msg))
end

local function prefixedOption(name)
    return string.format("%s.%s", pluginName, name)
end

local function getOption(name)
    local ok, value = pcall(config.GetGlobalOption, prefixedOption(name))
    if ok and value ~= nil then
        return value
    end
    return defaultOptions[name]
end

local function validateOptionValue(optionName, raw)
    if booleanOptions[optionName] then
        if type(raw) ~= "boolean" then
            local fallback = defaultOptions[optionName]
            return fallback, string.format(
                "md_tasks.%s must be true or false (got %q); using %s",
                optionName, tostring(raw), tostring(fallback))
        end
        return raw, nil
    end
    if optionName == "inProgressMarker" then
        if type(raw) ~= "string" then
            return "", "md_tasks.inProgressMarker must be a string; using two-state tasks"
        end
        if raw == "" then
            return "", nil
        end
        if #raw ~= 1 or raw:byte(1) < 33 or raw:byte(1) > 126 then
            return "", string.format(
                "md_tasks.inProgressMarker must be empty or one printable ASCII character (got %q); using two-state tasks",
                raw)
        end
        if raw == "x" or raw == "X" or raw == "[" or raw == "]" then
            return "", string.format("md_tasks.inProgressMarker %q is reserved; using two-state tasks", raw)
        end
    elseif optionName == "linkOpenMode" then
        if type(raw) ~= "string" then
            return "vsplit", string.format(
                "md_tasks.%s must be a string (got %q); using 'vsplit'",
                optionName, raw)
        end
        if raw == "" or raw == "disable" or raw == "disabled" then
            -- prevent simple inaccuracy disable/disabled
            return "disabled", nil
        end

        local linkOpenModes = {
            tab = true,
            hsplit = true,
            vsplit = true
        }

        if not linkOpenModes[raw] then
            return "vsplit", string.format(
                "md_tasks.%s must be 'tab'/'hsplit'/'vsplit'/'disabled' (got %q); using 'vsplit'",
                optionName, raw)
        end
        -- otherwise return raw - below
    end
    return raw, nil
end

local function warnInvalidOptionValue(optionName, warning)
    if warning == warnings[optionName] then
        -- already warned, prevent repeating
        return
    end
    warnings[optionName] = warning
    dbgLog(warning)
    local ok, err = pcall(function()
        micro.InfoBar():Error(warning)
    end)
    if not ok then
        dbgLog("Could not display warning: " .. tostring(err))
    end
end

local function getValidatedOptionValue(optionName)
    local value, warning = validateOptionValue(optionName, getOption(optionName))
    -- micro.InfoBar():Message(optionName .. ": " .. tostring(value) .. " // " .. tostring(warning))
    if warning then
        warnInvalidOptionValue(optionName, warning)
    else
        warnings[optionName] = nil
    end
    return value
end

local function isMarkdownFile(bp)
    local ft = bp.Buf:FileType()
    if ft then
        ft = string.lower(ft)
        if ft == "markdown" or ft == "md" or ft == "gfm" then
            return true
        end
    end
    local name = bp.Buf:GetName()
    if name then
        name = string.lower(name)
        if name:match("%.md$") or name:match("%.markdown$") then
            return true
        end
    end
    return false
end

----------------
-- Tasks section

-- Parses a single markdown list line. Returns nil when the line is not a list
-- item. When the line is a task, `state` contains the single character inside
-- the checkbox and `body` is the remaining task text.
local function parseListLine(line)
    if not line then
        return nil
    end
    local indent, marker, separator, rest = line:match("^(%s*)([-*+])(%s+)(.*)$")
    local ordered = false
    local number = nil
    local delimiter = nil
    if not marker then
        indent, number, delimiter, separator, rest = line:match("^(%s*)(%d+)([.)])(%s+)(.*)$")
        if not number then
            return nil
        end
        ordered = true
        marker = number .. delimiter
    end
    local parsed = {
        indent = indent,
        marker = marker,
        ordered = ordered,
        number = number and tonumber(number) or nil,
        delimiter = delimiter,
        separator = separator,
        rest = rest,
        state = nil,
        body = rest,
    }
    local openPos, closePos, state = rest:find("%[([^%]]*)%]")
    if openPos == 1 and state and #state == 1 then
        local nextChar = rest:sub(closePos + 1, closePos + 1)
        if nextChar == "" or nextChar:match("%s") then
            parsed.state = state
            parsed.body = rest:sub(closePos + 1)
        end
    end
    return parsed
end

local function isDoneState(state)
    return state == "x" or state == "X"
end

local function nextTaskState(state)
    local marker = getValidatedOptionValue("inProgressMarker")
    if isDoneState(state) then
        return " "
    end
    if marker ~= "" and state == marker then
        return "x"
    end
    if state == " " then
        if marker == "" then
            return "x"
        end
        return marker
    end
    return " "
end

local function findTrailingDoneStamp(text)
    local searchFrom = 1
    while true do
        local startPos = text:find("@done(", searchFrom, true)
        if startPos == nil then return nil end
        local openPos = startPos + 5
        local depth = 0
        local closePos = nil
        for i = openPos, #text do
            local ch = text:sub(i, i)
            if ch == "(" then
                depth = depth + 1
            elseif ch == ")" then
                depth = depth - 1
                if depth == 0 then
                    closePos = i
                    break
                end
            end
        end
        if closePos ~= nil and text:sub(closePos + 1):match("^%s*$") then
            return startPos, closePos
        end
        searchFrom = startPos + 1
    end
end

local function stripDoneStamp(text)
    local startPos = findTrailingDoneStamp(text)
    if startPos == nil then return text end
    return (text:sub(1, startPos - 1):gsub("%s+$", ""))
end

local function getDoneStampFormat()
    local format = getOption("doneStampFormat")
    if type(format) ~= "string" or format == "" then
        return defaultOptions.doneStampFormat
    end
    return format
end

local function formatDoneStamp()
    local format = getDoneStampFormat()
    local ok, stamp = pcall(os.date, format)
    if ok and type(stamp) == "string" then
        return stamp
    end
    micro.Log(string.format("md_tasks: invalid doneStampFormat %q; using default", format))
    return os.date(defaultOptions.doneStampFormat)
end

local function applyDoneStamp(body, stamp)
    local trimmed = body:gsub("%s+$", "")
    local tag = "@done(" .. stamp .. ")"
    local startPos = findTrailingDoneStamp(trimmed)
    if startPos ~= nil then
        trimmed = trimmed:sub(1, startPos - 1):gsub("%s+$", "")
    end
    return trimmed .. " " .. tag
end

local function getLineRange(bp)
    local cursor = bp.Cursor
    if not cursor:HasSelection() then
        return cursor.Y, cursor.Y
    end
    local sel = -cursor.CurSelection
    local startLine, endLine = sel[1].Y, sel[2].Y
    local startX, endX = sel[1].X, sel[2].X
    if startLine > endLine or (startLine == endLine and startX > endX) then
        startLine, endLine = endLine, startLine
        startX, endX = endX, startX
    end
    if startLine ~= endLine and endX == 0 then
        endLine = endLine - 1
    end
    return startLine, endLine
end

local function saveSelection(bp)
    if not bp.Cursor:HasSelection() then
        return nil
    end
    local sel = -bp.Cursor.CurSelection
    return {
        { X = sel[1].X, Y = sel[1].Y },
        { X = sel[2].X, Y = sel[2].Y },
    }
end

local function clampLoc(bp, loc)
    local line = bp.Buf:Line(loc.Y)
    if line and loc.X > #line then
        loc.X = #line
    end
end

local function shiftLocByDeltas(loc, deltas)
    local delta = deltas[loc.Y]
    if delta then
        loc.X = math.max(0, loc.X + delta)
    end
end

local function shiftLocByInsertions(loc, insertions)
    local insertion = insertions[loc.Y]
    if insertion and loc.X >= insertion.X then
        loc.X = loc.X + insertion.Delta
    end
end

local function restoreSelection(bp, saved)
    if not saved then
        return
    end
    local sel = bp.Cursor.CurSelection
    sel[1].X = saved[1].X
    sel[1].Y = saved[1].Y
    sel[2].X = saved[2].X
    sel[2].Y = saved[2].Y
    clampLoc(bp, sel[1])
    clampLoc(bp, sel[2])
end

local function applyRangeEdit(bp, startLine, endLine, newLines)
    local oldLines = {}
    for y = startLine, endLine do
        oldLines[#oldLines + 1] = bp.Buf:Line(y) or ""
    end
    if #newLines ~= #oldLines then
        return false
    end
    local deltas = {}
    for i, newLine in ipairs(newLines) do
        local oldLine = oldLines[i]
        if newLine ~= oldLine then
            local y = startLine + i - 1
            deltas[#deltas + 1] = {
                Text = newLine,
                Start = buffer.Loc(0, y),
                End = buffer.Loc(#oldLine, y),
            }
        end
    end
    if #deltas == 0 then
        return false
    end
    bp.Buf:MultipleReplace(deltas)
    return true
end

function toggleTask(bp)
    if not isMarkdownFile(bp) then return false end
    local startLine, endLine = getLineRange(bp)
    local saved = saveSelection(bp)
    local changed = 0
    local newLines = {}
    for y = startLine, endLine do
        local line = bp.Buf:Line(y) or ""
        local parsed = parseListLine(line)
        if parsed and parsed.state then
            local newState = nextTaskState(parsed.state)
            local body = parsed.body
            if isDoneState(parsed.state) and newState == " " and getValidatedOptionValue("removeDoneStampOnUncheck") then
                body = stripDoneStamp(body)
            end
            newLines[#newLines + 1] = parsed.indent .. parsed.marker .. parsed.separator ..
                "[" .. newState .. "]" .. body
            changed = changed + 1
        else
            newLines[#newLines + 1] = line
        end
    end
    if changed > 0 then
        applyRangeEdit(bp, startLine, endLine, newLines)
    end
    restoreSelection(bp, saved)
    bp.Cursor:Relocate()
    if changed == 0 then
        micro.InfoBar():Message("md_tasks: no tasks found")
    end
    return true
end

function completeTask(bp)
    if not isMarkdownFile(bp) then return false end
    local startLine, endLine = getLineRange(bp)
    local saved = saveSelection(bp)
    local stamp
    local changed = 0
    local newLines = {}
    local insertions = {}
    for y = startLine, endLine do
        local line = bp.Buf:Line(y) or ""
        local parsed = parseListLine(line)
        if parsed and parsed.state then
            stamp = stamp or formatDoneStamp()
            local body = applyDoneStamp(parsed.body, stamp)
            local newLine = parsed.indent .. parsed.marker .. parsed.separator ..
                "[x]" .. body
            newLines[#newLines + 1] = newLine
            insertions[y] = { X = #line, Delta = #newLine - #line }
            changed = changed + 1
        else
            newLines[#newLines + 1] = line
        end
    end
    if changed > 0 then
        applyRangeEdit(bp, startLine, endLine, newLines)
    end
    if saved then
        shiftLocByInsertions(saved[1], insertions)
        shiftLocByInsertions(saved[2], insertions)
        restoreSelection(bp, saved)
    else
        shiftLocByInsertions(bp.Cursor, insertions)
    end
    bp.Cursor:Relocate()
    if changed == 0 then
        micro.InfoBar():Message("md_tasks: no tasks found")
    end
    return true
end

function makeTask(bp)
    if not isMarkdownFile(bp) then return false end
    local startLine, endLine = getLineRange(bp)
    local saved = saveSelection(bp)
    local cursor = { X = bp.Cursor.X, Y = bp.Cursor.Y }
    local taskPrefix = "[ ] "
    local changed = 0
    local newLines = {}
    local insertions = {}
    for y = startLine, endLine do
        local line = bp.Buf:Line(y) or ""
        local parsed = parseListLine(line)
        if parsed and not parsed.state then
            local prefix = parsed.indent .. parsed.marker .. parsed.separator
            insertions[y] = { X = #prefix, Delta = #taskPrefix }
            if parsed.body and parsed.body:match("%S") then
                newLines[#newLines + 1] = prefix .. taskPrefix .. parsed.body
            else
                newLines[#newLines + 1] = prefix .. taskPrefix
            end
            changed = changed + 1
        else
            newLines[#newLines + 1] = line
        end
    end
    if changed > 0 then
        applyRangeEdit(bp, startLine, endLine, newLines)
    end
    if saved then
        shiftLocByInsertions(saved[1], insertions)
        shiftLocByInsertions(saved[2], insertions)
        restoreSelection(bp, saved)
    else
        shiftLocByInsertions(cursor, insertions)
        bp.Cursor.X = cursor.X
        bp.Cursor.Y = cursor.Y
    end
    bp.Cursor:Relocate()
    bp.Cursor:StoreVisualX()
    if changed == 0 then
        micro.InfoBar():Message("md_tasks: no list items found")
    end
    return true
end

local function handleListContinuation(bp)
    local cursor = bp.Cursor
    local lineIndex = cursor.Y
    if lineIndex <= 0 then
        return
    end
    local prevLine = bp.Buf:Line(lineIndex - 1)
    local parsed = parseListLine(prevLine)
    if not parsed then
        return
    end
    local content = parsed.state and parsed.body or parsed.rest
    if content:match("%S") == nil and getValidatedOptionValue("enableListCleanup") then
        local currentLine = bp.Buf:Line(lineIndex)
        if currentLine and currentLine:match("^%s*$") then
            -- Remove the empty list item line together with its newline so
            -- exiting the list leaves a single blank line, not two.
            bp.Buf:Remove(buffer.Loc(0, lineIndex - 1), buffer.Loc(#currentLine, lineIndex))
            cursor.Y = lineIndex - 1
            cursor.X = 0
            cursor:Relocate()
            cursor:StoreVisualX()
        else
            bp.Buf:Replace(buffer.Loc(0, lineIndex - 1), buffer.Loc(#prevLine, lineIndex - 1), "")
        end
        return
    end
    local indent = parsed.indent
    local marker
    if parsed.ordered then
        marker = string.format("%d%s", (parsed.number or 0) + 1, parsed.delimiter)
    else
        marker = parsed.marker
    end
    local prefix = indent .. marker .. " "
    if parsed.state then
        prefix = prefix .. "[ ] "
    end
    local currentLine = bp.Buf:Line(lineIndex) or ""
    local currentIndent = currentLine:match("^%s*") or ""
    local currentRest = currentLine:sub(#currentIndent + 1)
    bp.Buf:Replace(buffer.Loc(0, lineIndex), buffer.Loc(#currentLine, lineIndex),
        prefix .. currentRest)
    cursor.X = #prefix
    cursor.Y = lineIndex
    cursor:Relocate()
    cursor:StoreVisualX()
end

function onInsertNewline(bp)
    if not isMarkdownFile(bp) then return true end
    if not getValidatedOptionValue("enableListContinuation") then
        return true
    end
    handleListContinuation(bp)
    return true
end

-----------------------
-- Smart Indent/Outdent

local function getIndentUnit(bp)
    local tabsize = bp.Buf.Settings["tabsize"] or 4
    if bp.Buf.Settings["tabstospaces"] then
        return string.rep(" ", tabsize)
    end
    return "\t"
end

function indentLine(bp)
    if not isMarkdownFile(bp) then return false end
    if not getValidatedOptionValue("enableSmartIndent") then return false end

    local startLine, endLine = getLineRange(bp)
    local saved = saveSelection(bp)
    local changed = 0
    local unit = getIndentUnit(bp)
    local deltas = {}
    local newLines = {}

    for y = startLine, endLine do
        local line = bp.Buf:Line(y) or ""
        local parsed = parseListLine(line)
        if parsed then  -- list/task line
            local newIndent = parsed.indent .. unit
            newLines[#newLines + 1] = newIndent .. line:sub(#parsed.indent + 1)
            deltas[y] = #newIndent - #parsed.indent
            changed = changed + 1
        else
            newLines[#newLines + 1] = line
        end
    end
    if changed > 0 then
        applyRangeEdit(bp, startLine, endLine, newLines)
    end
    if saved then
        shiftLocByDeltas(saved[1], deltas)
        shiftLocByDeltas(saved[2], deltas)
        restoreSelection(bp, saved)
    else
        shiftLocByDeltas(bp.Cursor, deltas)
    end
    bp.Cursor:Relocate()
    return changed > 0  -- true if handled, false to pass through
end

function outdentLine(bp)
    if not isMarkdownFile(bp) then return false end
    if not getValidatedOptionValue("enableSmartIndent") then return false end

    local startLine, endLine = getLineRange(bp)
    local saved = saveSelection(bp)
    local changed = 0
    local tabsize = bp.Buf.Settings["tabsize"] or 4
    local deltas = {}
    local newLines = {}

    for y = startLine, endLine do
        local line = bp.Buf:Line(y) or ""
        local parsed = parseListLine(line)
        if parsed and #parsed.indent > 0 then
            local indent = parsed.indent
            local newIndent
            if indent:sub(1, 1) == "\t" then
                newIndent = indent:sub(2)  -- remove one tab
            else
                -- Remove up to tabsize leading spaces
                local spacesToRemove = math.min(tabsize, indent:match("^ *"):len())
                newIndent = indent:sub(spacesToRemove + 1)
            end
            newLines[#newLines + 1] = newIndent .. line:sub(#indent + 1)
            deltas[y] = #newIndent - #indent
            changed = changed + 1
        else
            newLines[#newLines + 1] = line
        end
    end
    if changed > 0 then
        applyRangeEdit(bp, startLine, endLine, newLines)
    end

    if saved then
        shiftLocByDeltas(saved[1], deltas)
        shiftLocByDeltas(saved[2], deltas)
        restoreSelection(bp, saved)
    else
        shiftLocByDeltas(bp.Cursor, deltas)
    end
    bp.Cursor:Relocate()
    return changed > 0
end

function joinListItems(bp)
    if not isMarkdownFile(bp) then return false end

    local startLine, endLine = getLineRange(bp)
    local firstLine = bp.Buf:Line(startLine)
    local first = parseListLine(firstLine)
    if not first then return false end

    if startLine == endLine then
        endLine = startLine + 1
    end

    local lastY = startLine
    local parts = {}
    for y = startLine + 1, endLine do
        local line = bp.Buf:Line(y)
        if not line or line:match("^%s*$") then break end

        local parsed = parseListLine(line)
        if not parsed then break end

        local body = parsed.state and parsed.body or parsed.rest
        body = body:gsub("^%s+", ""):gsub("%s+$", "")
        if body ~= "" then
            parts[#parts + 1] = body
        end
        lastY = y
    end

    if lastY == startLine then return false end

    local joined = firstLine
    if #parts > 0 then
        joined = joined:gsub("%s+$", "") .. " " .. table.concat(parts, " ")
    end

    local lastLine = bp.Buf:Line(lastY) or ""
    -- bp.Buf:MultipleReplace({
    --     {
    --         Text = joined,
    --         Start = buffer.Loc(0, startLine),
    --         End = buffer.Loc(#lastLine, lastY),
    --     }
    -- })
    bp.Buf:Replace(buffer.Loc(0, startLine), buffer.Loc(#lastLine, lastY), joined)

    bp.Cursor:ResetSelection()
    bp.Cursor.X = #joined
    bp.Cursor.Y = startLine
    bp.Cursor:Relocate()
    bp.Cursor:StoreVisualX()
    return true
end

----------------
-- Links section

local function getWikiLink(bp)
    local line = bp.Buf:Line(bp.Cursor.Y)
    if line == nil then return nil end

    local cursor = bp.Cursor.X + 1
    local best = nil
    local searchFrom = 1
    while true do
      local openStart = line:find("[[", searchFrom, true)
      if openStart == nil then break end
      local closeStart = line:find("]]", openStart + 2, true)
      if closeStart == nil then break end
      local linkEnd = closeStart + 1
      if cursor >= openStart and cursor <= linkEnd then
        if best == nil or (linkEnd - openStart) < (best.finish - best.start) then
          best = { start = openStart, finish = closeStart }
        end
      end
      searchFrom = openStart + 1
    end

    if best == nil then return nil end
    return line:sub(best.start + 2, best.finish - 1)
end

local function findForbiddenWikiLinkChar(segment)
    -- restricted characters to prevent shell/cross-platform file name issues
    local forbiddenWikiLinkChars = {
        "*", "?", "$", "&", ":", ";", "|", "<", ">",
        "[", "]", "`", "'", '"', "\\", "\t",
        -- "(", ")", "{", "}", "#",
    }
    for _, ch in ipairs(forbiddenWikiLinkChars) do
        if segment:find(ch, 1, true) then
            return ch
        end
    end
    return nil
end

local function validateWikiLink(link)
    if link == nil or link == "" then
        return nil
    end
    if link:match("^~/") or link:match("^[/\\]") or link:match("^%a:[/\\]") then
        return "absolute wiki links are not supported"
    end
    if link == "." or link == ".." then
        return "bare . or .. wiki links are not supported"
    end
    if link:sub(-1) == "/" then
        return "wiki links to directories are not supported"
    end

    for segment in link:gmatch("[^/]+") do
        local first = segment:sub(1, 1)
        if first == "-" or first == " " or first == "\t" then
            return "wiki link filenames may not start with '-' or whitespace"
        end
        if segment:sub(-1) == " " or segment:sub(-1) == "\t" then
            return "wiki link filenames may not end with whitespace"
        end
        local bad = findForbiddenWikiLinkChar(segment)
        if bad then
            return string.format("wiki link filename contains forbidden character %q", bad)
        end
    end

    return nil
end

local function getLinkedFile(bp)
    local link = getWikiLink(bp)
    if link == nil or link == "" then return nil end

    local err = validateWikiLink(link)
    if err then return nil, err end

    local base = link:match("([^/\\]+)$") or link
    local ext = base:match("%.([^%.]+)$")
    -- adding `.md` if no `.` or only digits extension
    -- so [[v1.2]] -> v1.2.md
    if ext == nil or ext:match("^%d+$") then
        return link .. ".md"
    end
    return link
end

local function fileExists(filePath)
  local ok, info = pcall(go_os.Stat, filePath)
  if ok then
    return info ~= nil
  end
  if io and io.open then
    local file = io.open(filePath, "r")
    if file then
      file:close()
      return true
    end
  end
  return false
end

local function getLocalDir(absolutePath)
    local dir = filepath.Dir(absolutePath)
    local isAbsolute = dir:sub(1, 1) == "/" or dir:sub(1, 1) == "\\" or dir:match("^%a:[/\\]") ~= nil
    if isAbsolute then
        return dir
    end
    local cwd, err = go_os.Getwd()
    if err ~= nil then
        micro.InfoBar():Error(err)
        return nil
    end
    return filepath.Join(cwd, dir)
end

function openLink(bp)
    if not isMarkdownFile(bp) then return false end
    local mode = getValidatedOptionValue("linkOpenMode")
    if not mode or mode == "disabled" then
        return false
    end

    local file, linkErr = getLinkedFile(bp)
    if linkErr then
        micro.InfoBar():Error("md_tasks: " .. linkErr)
        return true
    end
    if file == nil then return false end

    local dir = getLocalDir(bp.Buf.AbsPath)
    if dir == nil then return false end

    local filePath = filepath.Join(dir, file)
    if not fileExists(filePath) then
        micro.InfoBar():Message(string.format("md_tasks: warning: %q does not exist; opening new buffer", filePath))
    end
    bp:HandleCommand(string.format("%s %q", mode, filePath))

    return true
end

---------------
-- Init section

local function helpFileRegistered()
    local ok, files = pcall(config.ListRuntimeFiles, config.RTHelp)
    if not ok or type(files) ~= "table" then
        return false
    end
    for _, name in ipairs(files) do
        if name == "md_tasks" then
            return true
        end
    end
    return false
end

local function registerHelpFile()
    if helpFileRegistered() then
        return
    end
    config.AddRuntimeFile(pluginName, config.RTHelp, "help/md_tasks.md")
end

function init()
    for key, value in pairs(defaultOptions) do
        config.RegisterGlobalOption(pluginName, key, value)
    end
    getValidatedOptionValue("inProgressMarker")
    for optionName in pairs(booleanOptions) do
        getValidatedOptionValue(optionName)
    end
    getValidatedOptionValue("linkOpenMode")
    -- debug
    dbgLog("md_tasks init() completed")
end

function postinit()
    -- helpfile and bindings in postinit to survive config.Reload() in other plugins
    registerHelpFile()
    -- toggle task (default: `[ ]` ↔ `[x]`, with inProgressMarker "/": `[ ]` → `[~]` → `[x]` → `[ ]`)
    config.TryBindKey("Alt-x", "lua:md_tasks.toggleTask", false)
    -- complete task (`[x] @done(TIMESTAMP)`)
    config.TryBindKey("Alt-c", "lua:md_tasks.completeTask", false)
    -- make list item a task (`- ` → `- [ ] `)
    config.TryBindKey("Alt-t", "lua:md_tasks.makeTask", false)
    -- join current+next/selected list items
    config.TryBindKey("Alt-j", "lua:md_tasks.joinListItems", false)

    -- indent/outdent
    config.TryBindKey("Tab", "lua:md_tasks.indentLine|Autocomplete|IndentSelection|InsertTab", false)
    -- Micro does not recognize Shift-Tab because 
    -- terminal emulators send a specific escape sequence for Shift + Tab that Micro maps to Backtab
    config.TryBindKey("Backtab", "lua:md_tasks.outdentLine|CycleAutocompleteBack|OutdentSelection|OutdentLine", false)

    -- open [[link]] in new split/tab
    config.TryBindKey("F12", "lua:md_tasks.openLink", false)

    -- debug
    dbgLog("md_tasks postinit() completed")
end
