local gears = require("gears")
local awful = require("awful")
local naughty = require("naughty")

local consts = require("consts")
local helpers = require("helpers")

local widget = helpers.new_text_widget()
local current_notification
local refresh_pending = false

local function notify(volume, muted)
	local msg = muted and "Muted" or volume .. "%"
	current_notification = naughty.notify({
		title = "Volume",
		text = msg,
		urgency = "low",
		timeout = 1,
		replaces_id = current_notification and current_notification.id or nil,
	})
end

local function refresh()
	awful.spawn.easy_async_with_shell(
		"pactl get-sink-mute @DEFAULT_SINK@ 2>/dev/null | awk '{print $2}'; "
			.. "pactl get-sink-volume @DEFAULT_SINK@ 2>/dev/null | awk 'NR==1 {print $5}'",
		function(stdout)
			local lines = {}
			for line in (stdout or ""):gmatch("[^\r\n]+") do
				lines[#lines + 1] = line
			end
			local muted = lines[1] and lines[1]:match("%S+") or nil
			local volume = lines[2] and lines[2]:match("(%d+%%?)") or nil

			if muted == "yes" then
				widget:set_text("♪0% | ")
				return
			end
			if muted == "no" and volume then
				if not volume:find("%%") then
					volume = volume .. "%"
				end
				widget:set_text(string.format("♪%s | ", volume))
				return
			end

			widget:set_text("♪n/a | ")
		end
	)
end

local function refresh_debounced()
	if refresh_pending then
		return
	end
	refresh_pending = true
	gears.timer({
		timeout = 0.1,
		autostart = true,
		single_shot = true,
		callback = function()
			refresh_pending = false
			refresh()
		end,
	})
end

local function change(step)
	awful.spawn.easy_async_with_shell(
		"pactl set-sink-volume @DEFAULT_SINK@ " .. step .. " >/dev/null 2>&1",
		function(_, _, _, exit_code)
			if exit_code ~= 0 then
				widget:set_text("♪n/a | ")
				return
			end
			refresh()
			awful.spawn.easy_async_with_shell(
				"pactl get-sink-volume @DEFAULT_SINK@ 2>/dev/null | awk 'NR==1 {print $5}'",
				function(stdout)
					local volume = (stdout or ""):match("(%d+)")
					if volume then
						notify(volume, false)
					end
				end
			)
		end
	)
end

local function toggle_mute()
	awful.spawn.easy_async_with_shell(
		"pactl set-sink-mute @DEFAULT_SINK@ toggle >/dev/null 2>&1; pactl get-sink-mute @DEFAULT_SINK@ 2>/dev/null | awk '{print $2}'",
		function(stdout)
			local muted = (stdout or ""):match("%S+")
			if muted == "yes" then
				widget:set_text("♪0% | ")
				notify(0, true)
			elseif muted == "no" then
				refresh()
				awful.spawn.easy_async_with_shell(
					"pactl get-sink-volume @DEFAULT_SINK@ 2>/dev/null | awk 'NR==1 {print $5}'",
					function(vol)
						local volume = (vol or ""):match("(%d+)")
						if volume then
							notify(volume, false)
						end
					end
				)
			else
				widget:set_text("♪n/a | ")
			end
		end
	)
end

widget:buttons(gears.table.join(awful.button({}, 1, function()
	awful.spawn({ consts.terminal, "-e", "pulsemixer" })
end)))

local function start_subscribe()
	local ok, _ = pcall(function()
		awful.spawn.with_line_callback("pactl subscribe", {
			stdout = function(line)
				if line and (line:match("sink") or line:match("server")) then
					refresh_debounced()
				end
			end,
			exit = function()
				-- no tight restart loop; manual actions still refresh
			end,
		})
	end)
	if not ok then
		refresh()
	end
end

refresh()
start_subscribe()

return {
	widget = widget,
	change = change,
	toggle_mute = toggle_mute,
}
