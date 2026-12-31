local gears = require("gears")
local awful = require("awful")
local naughty = require("naughty")
local consts = require("consts")
local helpers = require("helpers")

local widget = helpers.new_text_widget()
local current_notification
local refresh_pending, subscribe_running

local function notify(volume, muted)
	current_notification = naughty.notify({
		title = "Volume",
		text = muted and "Muted" or volume .. "%",
		urgency = "low",
		timeout = 1,
		replaces_id = current_notification and current_notification.id or nil,
	})
end

local function refresh(opts)
	opts = opts or {}
	awful.spawn.easy_async_with_shell(
		"pactl get-sink-mute @DEFAULT_SINK@ 2>/dev/null | awk '{print \"MUTE=\"$2}'; pactl get-sink-volume @DEFAULT_SINK@ 2>/dev/null | awk 'NR==1 {print \"VOL=\"$5}'",
		function(stdout)
			local muted, vol
			for line in (stdout or ""):gmatch("[^\r\n]+") do
				muted = line:match("^MUTE=(%S+)") or muted
				vol = line:match("^VOL=(%d+)%%?") or vol
			end
			if muted == "yes" then
				widget:set_text("♪0% | ")
				if opts.notify then notify(0, true) end
			elseif muted == "no" and vol then
				widget:set_text(string.format("♪%s%% | ", vol))
				if opts.notify then notify(vol, false) end
			else
				widget:set_text("♪n/a | ")
			end
		end
	)
end

local function refresh_debounced()
	if refresh_pending then return end
	refresh_pending = true
	gears.timer.start_new(0.1, function()
		refresh_pending = false
		refresh()
		return false
	end)
end

local function change(step)
	awful.spawn.easy_async_with_shell("pactl set-sink-volume @DEFAULT_SINK@ " .. step .. " >/dev/null 2>&1", function(_, _, _, code)
		if code ~= 0 then widget:set_text("♪n/a | ") return end
		refresh({ notify = true })
	end)
end

local function toggle_mute()
	awful.spawn.easy_async_with_shell("pactl set-sink-mute @DEFAULT_SINK@ toggle >/dev/null 2>&1", function(_, _, _, code)
		if code ~= 0 then widget:set_text("♪n/a | ") return end
		refresh({ notify = true })
	end)
end

widget:buttons(gears.table.join(awful.button({}, 1, function()
	awful.spawn({ consts.terminal, "-e", "pulsemixer" })
end)))

local start_subscribe
start_subscribe = function()
	if subscribe_running then return end
	subscribe_running = true
	local ok, pid = pcall(function()
		return awful.spawn.with_line_callback("pactl subscribe", {
			stdout = function(line)
				if line and (line:match("sink") or line:match("server")) then refresh_debounced() end
			end,
			exit = function()
				subscribe_running = false
				gears.timer.start_new(5, function() refresh(); start_subscribe(); return false end)
			end,
		})
	end)
	if not ok or type(pid) == "string" then
		subscribe_running = false
		gears.timer.start_new(5, function() start_subscribe(); return false end)
	end
end

refresh()
start_subscribe()

return { widget = widget, change = change, toggle_mute = toggle_mute }
