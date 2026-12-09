-- koreader-proxy.lua - read and change the HTTP proxy in KOReader settings.
--
-- Runs with KOReader's own luajit, from the KOReader folder, so the file is
-- written with KOReader's own serializer (frontend/dump.lua), in the format
-- KOReader writes itself. Only two keys change: http_proxy and
-- http_proxy_enabled (see frontend/ui/network/manager.lua in KOReader).
--
-- usage:
--   luajit koreader-proxy.lua SETTINGS status
--   luajit koreader-proxy.lua SETTINGS set PROXY PREVFILE
--   luajit koreader-proxy.lua SETTINGS restore PREVFILE
--   luajit koreader-proxy.lua SETTINGS catalogs
--
-- set     stores the old values in PREVFILE (only if PREVFILE does not exist
--         yet, so the first old values survive repeated calls), then sets
--         the proxy and turns it on.
-- restore puts the old values back and deletes PREVFILE.
-- The new file is written to SETTINGS.tmp, loaded again as a check, and
-- only then renamed over SETTINGS. Exit code 0 on success.

package.path = "frontend/?.lua;common/?.lua;" .. package.path

local file, action = arg[1], arg[2]

local function die(text)
    io.stderr:write("koreader-proxy: " .. text .. "\n")
    os.exit(1)
end

local function load_settings(path)
    local f = io.open(path, "rb")
    if not f then return {} end
    f:close()
    local ok, data = pcall(dofile, path)
    if not ok or type(data) ~= "table" then
        die("cannot read " .. path)
    end
    return data
end

local function write_settings(path, data)
    local ok, dump = pcall(require, "dump")
    if not ok then die("KOReader serializer (dump) not found") end
    local text = "-- " .. path .. "\nreturn " .. dump(data, nil, true) .. "\n"
    local tmp = path .. ".tmp"
    local f = io.open(tmp, "wb")
    if not f then die("cannot write " .. tmp) end
    f:write(text)
    f:close()
    local ok2, check = pcall(dofile, tmp)
    if not ok2 or type(check) ~= "table" then
        os.remove(tmp)
        die("check of the new file failed")
    end
    for k, v in pairs(data) do
        if type(v) ~= "table" and check[k] ~= v then
            os.remove(tmp)
            die("check of the new file failed at " .. tostring(k))
        end
    end
    local ok3, err = os.rename(tmp, path)
    if not ok3 then
        os.remove(tmp)
        die("cannot replace " .. path .. ": " .. tostring(err))
    end
end

local function enc(v)
    if v == nil then return "nil" end
    if v == true then return "true" end
    if v == false then return "false" end
    return "s:" .. tostring(v)
end

local function dec(s)
    if s == nil or s == "nil" then return nil end
    if s == "true" then return true end
    if s == "false" then return false end
    return (s:gsub("^s:", ""))
end

local data = load_settings(file)

if action == "status" then
    io.write("enabled=", enc(data.http_proxy_enabled), "\n")
    io.write("proxy=", enc(data.http_proxy), "\n")

elseif action == "set" then
    local proxy, prevfile = arg[3], arg[4]
    if not proxy or not proxy:match("^http://127%.0%.0%.1:%d+$") then die("bad proxy") end
    if not prevfile then die("prevfile missing") end
    local pf = io.open(prevfile, "rb")
    if pf then
        pf:close()
    else
        pf = io.open(prevfile, "wb")
        if not pf then die("cannot write " .. prevfile) end
        pf:write("enabled=", enc(data.http_proxy_enabled), "\n", "proxy=", enc(data.http_proxy), "\n")
        pf:close()
    end
    data.http_proxy = proxy
    data.http_proxy_enabled = true
    write_settings(file, data)

elseif action == "restore" then
    local prevfile = arg[3]
    local pf = prevfile and io.open(prevfile, "rb")
    if not pf then die("nothing to restore") end
    local prev = {}
    for line in pf:lines() do
        local k, v = line:match("^(%w+)=(.*)$")
        if k then prev[k] = v end
    end
    pf:close()
    data.http_proxy_enabled = dec(prev.enabled)
    data.http_proxy = dec(prev.proxy)
    write_settings(file, data)
    os.remove(prevfile)

elseif action == "catalogs" then
    -- One URL per line: the OPDS catalogs the user added in KOReader.
    -- User name and password are not printed.
    if type(data.opds_servers) == "table" then
        for _, server in ipairs(data.opds_servers) do
            if type(server) == "table" and type(server.url) == "string" then
                io.write(server.url, "\n")
            end
        end
    end

else
    die("usage: koreader-proxy.lua SETTINGS status|set PROXY PREVFILE|restore PREVFILE|catalogs")
end
