PATH = "/home/slither/repos/smb/smb-mapping/"
NO_COINS = true
AREAS = {}

-- SMB1 ---
for i = 0, 2, 1 do table.insert(AREAS, 0x00 + i) end
table.insert(AREAS, 0x09) -- W32-1
for i = 0, 21, 1 do table.insert(AREAS, 0x20 + i) end
for i = 0, 2, 1 do table.insert(AREAS, 0x40 + i) end
table.insert(AREAS, 0x44) -- W36-3
for i = 0, 5, 1 do table.insert(AREAS, 0x60 + i) end
-- ]] --

-- SMB2J --
for i = 0, 7, 1 do table.insert(AREAS, 0x00 + i) end
for i = 0, 28, 1 do
    if i == 23 or i == 25 or i == 26 then goto continue end
    table.insert(AREAS, 0x20 + i)
    ::continue::
end
for i = 0, 4, 1 do table.insert(AREAS, 0x40 + i) end
for i = 0, 9, 1 do table.insert(AREAS, 0x60 + i) end
for i = 0, 0, 1 do table.insert(AREAS, 0x80 + i) end
for i = 0, 11, 1 do table.insert(AREAS, 0xa0 + i) end
for i = 0, 1, 1 do table.insert(AREAS, 0xc0 + i) end
for i = 0, 3, 1 do table.insert(AREAS, 0xe0 + i) end
-- ]] --

function u32le(n)
    local s = ""
    for _ = 0, 3, 1 do
        s = s .. string.char(n % 256)
        n = math.floor(n / 256)
    end
    return s
end

function get_header(width, height)
    local OFFSET = 310
    local palette_file = assert(io.open(PATH .. "palette.pal", "rb"))
    local palette = palette_file:read("a")
    palette_file:close()

    local size = width * height
    local header = "BM" .. u32le(size + OFFSET) .. string.char(0, 0, 0, 0) .. u32le(OFFSET) .. string.char(40, 0, 0, 0) .. u32le(width) .. u32le(height) .. string.char(1, 0, 8, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 64, 0, 0, 0, 0, 0, 0, 0)

    for i = 0, 63, 1 do
        local rgb = 0
        for j = 1, 3, 1 do
            rgb = rgb * 256 + string.byte(palette, 3 * i + j)
        end
        palette_lookup[rgb] = i
        header = header .. string.reverse(palette:sub(i * 3 + 1, i * 3 + 3)) .. string.char(0)
    end

    return header
end

function get_line()
    if (skip) then
        skip = false
        return
    end
    if (emu.getState().frameCount < 196) then return end
    if (ended) then return end

    local width = emu.read(0x72a, emu.memType.nesDebug) * 256 + 512
    local screen = emu.getScreenBuffer()
    for i = 0, 239, 1 do
        for j = 0, 3, 1 do
            if (x + j + 1 > width) then goto continue end
            level[i][x + j + 1] = palette_lookup[screen[i * 256 + j + 1]]
        end
        ::continue::
    end

    x = emu.read(0x71a, emu.memType.nesDebug) * 256 + emu.read(0x71c, emu.memType.nesDebug)

    if (x > width) then
        ended = true
        init_callback = emu.addEventCallback(init, emu.eventType.endFrame)

        local path = PATH .. string.format("%02x", area) .. ".bmp"
        image_file = assert(io.open(path, "wb"))

        image_file:write(get_header(width, 240))
        for i = 239, 0, -1 do
            image_file:write(string.char(table.unpack(level[i])))
        end
        image_file:close()

        emu.log("saved " .. path)

        return
    end
end

function mem_write()
    emu.write(0x750, area, emu.memType.nesDebug) -- area pointer
    emu.write(0x9, 0x00, emu.memType.nesDebug) -- frame counter
    emu.write(0xe, 0x08, emu.memType.nesDebug) -- player state
    emu.write(0x57, 0x40, emu.memType.nesDebug) -- player x speed
    emu.write(0xce, 0xf0, emu.memType.nesDebug) -- player y pos
    emu.write(0x723, 0x00, emu.memType.nesDebug) -- disable scroll lock
    emu.write(0x745, 0x00, emu.memType.nesDebug) -- disable castle loop
    emu.write(0x7ec, 0x01, emu.memType.nesDebug) -- make timer stop counting down (smb2j)
    emu.write(0x7f8, 0x01, emu.memType.nesDebug) -- make timer stop counting down (smb1)
    emu.write(0x0d, 0x27, emu.memType.nesPaletteRam) -- coin palette
    emu.write(0x00, 0x0d, emu.memType.nesPaletteRam) -- background colour

    if (area >= 0x80) then
        emu.write(0x7fb, 0x01, emu.memType.nesDebug)
    end

    if (not NO_COINS) then return end

    for _, i in ipairs({ 0x1a50, 0x1a60, 0x1a70, 0x1a80, 0x1c20, 0x1c30, 0x1c40, 0x1c50 }) do
        for j = 0, 7, 1 do
            emu.write(i + j, 0x00, emu.memType.nesPpuDebug)
        end
        for j = 8, 15, 1 do
            emu.write(i + j, (area % 0x80) < 0x20 and 0xff or 0x00, emu.memType.nesPpuDebug)
        end
    end
end

function input()
    if (emu.getState().frameCount == 37) then emu.setInput({ start = true }, 0) end
end

local a = 1
function init()
    x = 0
    area = AREAS[a]
    a = a + 1

    if (area == nil) then
        emu.breakExecution()
        return
    end

    level = {}
    for i = 0, 239, 1 do
        level[i] = {}
    end

    palette_lookup = {}
    get_header(0, 240)

    ended = false
    emu.reset()
    emu.removeEventCallback(init_callback, emu.eventType.endFrame)
    if (not _callbacks) then
        emu.addEventCallback(input, emu.eventType.nmi)
        emu.addEventCallback(mem_write, emu.eventType.startFrame)
        emu.addEventCallback(get_line, emu.eventType.endFrame)
        _callbacks = true
    end

    skip = true
end

init_callback = emu.addEventCallback(init, emu.eventType.endFrame)
