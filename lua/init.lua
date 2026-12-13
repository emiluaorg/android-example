local system = require("system")
local fs = require("filesystem")
local pipe = require("pipe")
local stream = require("stream")
local qt = require("qt6")

local ok, qml = pcall(qt.load_qml, "qrc:/EmiluaNotes/main.qml")
if not ok then
    for _, message in ipairs(qml.errors) do print(message) end
    error(qml)
end
local path = qml.object("notesPath()")
fs.create_directories(fs.path.new(path).parent_path)

local function read_notes()
    local ok, fd = pcall(fs.open, fs.path.new(path), {"read_only"})
    if not ok then return "" end
    local input = pipe.read_stream.new(fd)
    local size = fs.file_size(fs.path.new(path))
    if size == 0 then
        input:close()
        return ""
    end
    local buffer = byte_span.new(size)
    local n = stream.read_all(input, buffer)
    input:close()
    return tostring(buffer:sub(1, n))
end

local function append_note(text)
    local fd = fs.open(fs.path.new(path),
        {"write_only", "create", "append"}, fs.mode(6, 0, 0))
    local output = pipe.write_stream.new(fd)
    stream.write_all(output, text .. "\n")
    output:close()
end

local function remove_note(index)
    local notes = read_notes()
    if notes == "" then return end
    local lines = {}
    for line in notes:gmatch("[^\n]+") do
        lines[#lines + 1] = line
    end
    if index < 0 or index >= #lines then return end
    table.remove(lines, index + 1)
    local fd = fs.open(fs.path.new(path),
        {"write_only", "create", "truncate"}, fs.mode(6, 0, 0))
    local output = pipe.write_stream.new(fd)
    if #lines > 0 then
        stream.write_all(output, table.concat(lines, "\n") .. "\n")
    end
    output:close()
end

qml.object["addNote(QString)"] = function(text)
    spawn(function()
        append_note(text)
        qml.object.notes = read_notes()
    end):detach()
end

qml.object["removeNote(int)"] = function(index)
    spawn(function()
        remove_note(index)
        qml.object.notes = read_notes()
    end):detach()
end

qml.object["visibleChanged(bool)"] = function(visible)
    if not visible then spawn(function() system.exit() end):detach() end
end
qml.engine["quit()"] = function() spawn(function() system.exit() end):detach() end

qml.object.notes = read_notes()
qml.object("show()")
