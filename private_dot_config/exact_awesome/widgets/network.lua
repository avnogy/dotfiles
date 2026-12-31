local gears = require("gears")
local awful = require("awful")
local helpers = require("helpers")
local consts = require("consts")

local widget = helpers.new_text_widget()
local prev_rx, prev_tx, prev_iface
local TIMEOUT = 5

local function safe_iface(iface)
	return iface and iface:match("^[%w%._:-]+$") and iface or nil
end

local function read_number(path)
	local f = io.open(path, "r")
	if not f then return nil end
	local n = tonumber(f:read("*a"))
	f:close()
	return n
end

local function cmdline(cmd)
	local p = io.popen(cmd)
	if not p then return nil end
	local line = p:read("*l")
	p:close()
	return line
end

local function update()
	local ok = pcall(function()
		local iface = nil
		local line = cmdline("ip route show default 2>/dev/null | head -1")
		iface = line and safe_iface(line:match("dev%s+(%S+)")) or nil

		local ip, wifi = "n/a", nil
		if iface then
			ip = cmdline("ip -4 addr show dev " .. iface .. " 2>/dev/null | awk '/inet / {print $2}' | cut -d/ -f1") or "n/a"
			local p = io.popen("nmcli -t -f GENERAL.CONNECTION device show " .. iface .. " 2>/dev/null")
			if p then
				for l in p:lines() do
					local essid = l:match("GENERAL.CONNECTION:%s*(.+)")
					if essid and essid ~= "" and essid ~= "--" then wifi = essid break end
				end
				p:close()
			end
		end

		local rx, tx
		if iface then
			rx = read_number("/sys/class/net/" .. iface .. "/statistics/rx_bytes")
			tx = read_number("/sys/class/net/" .. iface .. "/statistics/tx_bytes")
		end

		local rx_text, tx_text = "↓ 0B", "↑ 0B"
		if not iface or iface ~= prev_iface then
			prev_rx, prev_tx, prev_iface = nil, nil, iface
		end
		if rx and tx then
			if prev_rx and prev_tx and rx >= prev_rx and tx >= prev_tx then
				rx_text = "↓ " .. helpers.fmt_human((rx - prev_rx) / TIMEOUT, 1024)
				tx_text = "↑ " .. helpers.fmt_human((tx - prev_tx) / TIMEOUT, 1024)
			end
			prev_rx, prev_tx = rx, tx
		else
			prev_rx, prev_tx = nil, nil
		end

		if not iface then ip = "n/a" end
		widget:set_text(string.format("| %s: %s | %s %s | ", wifi or iface or "n/a", ip, rx_text, tx_text))
	end)
	if not ok then
		prev_rx, prev_tx = nil, nil
		widget:set_text("| n/a: n/a | ↓ 0B ↑ 0B | ")
	end
end

widget:buttons(gears.table.join(awful.button({}, 1, function()
	awful.spawn(consts.terminal .. " -e bash -c 'impala'")
end)))

gears.timer({ timeout = TIMEOUT, autostart = true, call_now = true, callback = update })
return widget
