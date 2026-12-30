local gears = require("gears")
local awful = require("awful")
local helpers = require("helpers")
local consts = require("consts")

local widget = helpers.new_text_widget()
local prev_rx, prev_tx
local prev_iface

local function safe_iface(iface)
	if iface and iface:match("^[%w%._:-]+$") then
		return iface
	end
	return nil
end

local function read_number(path)
	local f = io.open(path, "r")
	if not f then
		return nil
	end
	local n = tonumber(f:read("*a"))
	f:close()
	return n
end

local function update()
	local ok, err = pcall(function()
		local iface, ip, wifi = nil, "n/a", nil

		local p = io.popen("ip route show default 2>/dev/null | head -1")
		if p then
			local line = p:read("*l")
			p:close()
			iface = line and safe_iface(line:match("dev%s+(%S+)")) or nil
		end

		if iface then
			p = io.popen("ip -4 addr show dev " .. iface .. " 2>/dev/null | awk '/inet / {print $2}' | cut -d/ -f1")
			if p then
				ip = p:read("*l") or "n/a"
				p:close()
			end

			p = io.popen("nmcli -t -f GENERAL.CONNECTION device show " .. iface .. " 2>/dev/null")
			if p then
				for line in p:lines() do
					local essid = line:match("GENERAL.CONNECTION:%s*(.+)")
					if essid and essid ~= "" and essid ~= "--" then
						wifi = essid
						break
					end
				end
				p:close()
			end
		end

		local label = wifi or iface or "n/a"
		local rx, tx = nil, nil

		if iface then
			rx = read_number("/sys/class/net/" .. iface .. "/statistics/rx_bytes")
			tx = read_number("/sys/class/net/" .. iface .. "/statistics/tx_bytes")
		end

		local rx_text, tx_text = "n/a", "n/a"
		if not iface or iface ~= prev_iface then
			prev_rx, prev_tx = nil, nil
			prev_iface = iface
		end

		if rx and tx then
			if prev_rx and prev_tx and rx >= prev_rx and tx >= prev_tx then
				rx_text = "↓ " .. helpers.fmt_human(rx - prev_rx, 1024)
				tx_text = "↑ " .. helpers.fmt_human(tx - prev_tx, 1024)
			else
				rx_text = "↓ 0B"
				tx_text = "↑ 0B"
			end
			prev_rx, prev_tx = rx, tx
		else
			prev_rx, prev_tx = nil, nil
			rx_text, tx_text = "↓ 0B", "↑ 0B"
		end

		if not iface then
			label, ip = "n/a", "n/a"
		end

		widget:set_text(string.format("| %s: %s | %s %s | ", label, ip, rx_text, tx_text))
	end)

	if not ok then
		prev_rx, prev_tx = nil, nil
		widget:set_text("| n/a: n/a | ↓ 0B ↑ 0B | ")
	end
end

widget:buttons(gears.table.join(awful.button({}, 1, function()
	awful.spawn(consts.terminal .. " -e bash -c 'impala'")
end)))

gears.timer({ timeout = 1, autostart = true, call_now = true, callback = update })

return widget
