-- md_tasks: GFM task list helpers for Micro
-- Implements a shared task/list parser, smart list continuation,
-- configurable two/three-state toggling, and @done completion stamps.

VERSION = "0.1.0"

local micro = import("micro")
local buffer = import("micro/buffer")
local config = import("micro/config")

local pluginName = "md_tasks"

local defaultOptions = {
    inProgressMarker = "~",
    doneStampFormat = "%Y-%m-%d %H:%M",
    removeDoneStampOnUncheck = true,
    enableListContinuation = true,
    enableListCleanup = true,
}

local function qualifiedOption(name)
    return string.format("%s.%s", pluginName, name)
end

local function getOption(name)
    local ok, value = pcall(config.GetGlobalOption, qualifiedOption(name))
    if ok and value ~= nil then
        return value
    end
    return defaultOptions[name]
end

local lastInProgressWarning = nil

local function validateInProgressMarker(raw)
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
    return raw, nil
end

local function warnInvalidInProgressMarker(warning)
    if warning == lastInProgressWarning then
        return
    end
    lastInProgressWarning = warning
    micro.Log("md_tasks: " .. warning)
    local ok, err = pcall(function()
        micro.InfoBar():Error(warning)
    end)
    if not ok then
        micro.Log("md_tasks: could not display warning: " .. tostring(err))
    end
end

local function getInProgressMarker()
    local marker, warning = validateInProgressMarker(getOption("inProgressMarker"))
    if warning then
        warnInvalidInProgressMarker(warning)
    else
        lastInProgressWarning = nil
    end
    return marker
end

local function isMarkdownFile(bp)
    local ft = bp.Buf:FileType()
    if ft == "markdown" or ft == "md" then
        return true
    end
    local name = bp.Buf:GetName()
    if name and (name:match("%.md$") or name:match("%.markdown$")) then
        return true
    end
    return false
end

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
        local prefixLen = #indent + #marker + #separator
        parsed.state = state
        parsed.body = rest:sub(closePos + 1)
        parsed.checkboxStart = prefixLen + openPos - 1
        parsed.checkboxEnd = prefixLen + closePos - 1
    end
    return parsed
end

local function isDoneState(state)
    return state == "x" or state == "X"
end

local function nextTaskState(state)
    local marker = getInProgressMarker()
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

local function stripDoneStamp(text)
    return (text:gsub("%s*@done%([^%)]*%)%s*$", ""))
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
    local tag = " @done(" .. stamp .. ")"
    local replaced
    trimmed, replaced = trimmed:gsub("%s*@done%([^%)]*%)%s*$", tag)
    if replaced == 0 then
        return trimmed .. tag
    end
    return trimmed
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

local function toggleTaskCommand(bp, args)
    if not isMarkdownFile(bp) then
        return
    end
    local startLine, endLine = getLineRange(bp)
    local saved = saveSelection(bp)
    local changed = 0
    for y = startLine, endLine do
        local line = bp.Buf:Line(y)
        local parsed = parseListLine(line)
        if parsed and parsed.state then
            local newState = nextTaskState(parsed.state)
            local body = parsed.body
            if isDoneState(parsed.state) and newState == " " and getOption("removeDoneStampOnUncheck") then
                body = stripDoneStamp(body)
            end
            local newLine = parsed.indent .. parsed.marker .. parsed.separator ..
                "[" .. newState .. "]" .. body
            bp.Buf:Replace(buffer.Loc(0, y), buffer.Loc(#line, y), newLine)
            changed = changed + 1
        end
    end
    restoreSelection(bp, saved)
    bp.Cursor:Relocate()
    if changed == 0 then
        micro.InfoBar():Message("md_tasks: no tasks found")
    end
end

local function completeTaskCommand(bp, args)
    if not isMarkdownFile(bp) then
        return
    end
    local startLine, endLine = getLineRange(bp)
    local saved = saveSelection(bp)
    local stamp
    local changed = 0
    for y = startLine, endLine do
        local line = bp.Buf:Line(y)
        local parsed = parseListLine(line)
        if parsed and parsed.state then
            stamp = stamp or formatDoneStamp()
            local body = applyDoneStamp(parsed.body, stamp)
            local newLine = parsed.indent .. parsed.marker .. parsed.separator ..
                "[x]" .. body
            bp.Buf:Replace(buffer.Loc(0, y), buffer.Loc(#line, y), newLine)
            changed = changed + 1
        end
    end
    restoreSelection(bp, saved)
    bp.Cursor:Relocate()
    if changed == 0 then
        micro.InfoBar():Message("md_tasks: no tasks found")
    end
end

local function makeTaskCommand(bp, args)
    if not isMarkdownFile(bp) then
        return
    end
    local startLine, endLine = getLineRange(bp)
    local saved = saveSelection(bp)
    local changed = 0
    for y = startLine, endLine do
        local line = bp.Buf:Line(y)
        local parsed = parseListLine(line)
        if parsed and not parsed.state then
            local newLine
            if parsed.body and parsed.body:match("%S") then
                newLine = parsed.indent .. parsed.marker .. parsed.separator .. "[ ] " .. parsed.body
            else
                newLine = parsed.indent .. parsed.marker .. parsed.separator .. "[ ] "
            end
            bp.Buf:Replace(buffer.Loc(0, y), buffer.Loc(#line, y), newLine)
            changed = changed + 1
        end
    end
    restoreSelection(bp, saved)
    bp.Cursor:Relocate()
    if changed == 0 then
        micro.InfoBar():Message("md_tasks: no list items found")
    end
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
    if content:match("%S") == nil and getOption("enableListCleanup") then
        bp.Buf:Replace(buffer.Loc(0, lineIndex - 1), buffer.Loc(#prevLine, lineIndex - 1), "")
        local currentLine = bp.Buf:Line(lineIndex)
        if currentLine and currentLine:match("^%s*$") then
            bp.Buf:Replace(buffer.Loc(0, lineIndex), buffer.Loc(#currentLine, lineIndex), "")
            cursor.X = 0
            cursor:Relocate()
            cursor:StoreVisualX()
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
    if not isMarkdownFile(bp) then
        return true
    end
    if not getOption("enableListContinuation") then
        return true
    end
    handleListContinuation(bp)
    return true
end

local function log(message)
    micro.Log(string.format("[%s] %s", pluginName, message))
end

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
    getInProgressMarker()
    log("md_tasks init() completed") -- debug
end

function postinit()
    config.MakeCommand("mdTasksToggle", toggleTaskCommand, config.NoComplete)
    config.MakeCommand("mdTasksComplete", completeTaskCommand, config.NoComplete)
    config.MakeCommand("mdTasksMakeTask", makeTaskCommand, config.NoComplete)
    registerHelpFile()
    config.TryBindKey("Alt-x", "command:mdTasksToggle", false)
    config.TryBindKey("Alt-c", "command:mdTasksComplete", false)
    config.TryBindKey("Alt-t", "command:mdTasksMakeTask", false)
    log("md_tasks postinit() completed") -- debug
end
