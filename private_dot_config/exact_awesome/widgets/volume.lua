local gears = require("gears")
local awful = require("awful")
local naughty = require("naughty")

local consts = require("consts")
local helpers = require("helpers")

local widget = helpers.new_text_widget()
local current_notification
local refresh_pending = false
local subscribe_running = false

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

local function refresh(opts)
	opts = opts or {}
	awful.spawn.easy_async_with_shell(
		"pactl get-sink-mute @DEFAULT_SINK@ 2>/dev/null | awk '{print \"MUTE=\"$2}'; "
			.. "pactl get-sink-volume @DEFAULT_SINK@ 2>/dev/null | awk 'NR==1 {print \"VOL=\"$5}'",
		function(stdout)
			local muted, vol = nil, nil
			for line in (stdout or ""):gmatch("[^\r\n]+") do
				local m = line:match("^MUTE=(%S+)")
				local v = line:match("^VOL=(%d+)%%?")
				if m then
					muted = m
				end
				if v then
					vol = v
				end
			end

			if muted == "yes" then
				widget:set_text("♪0% | ")
				if opts.notify then
					notify(0, true)
				end
				return
			end

			if muted == "no" and vol then
				widget:set_text(string.format("♪%s%% | ", vol))
				if opts.notify then
					notify(vol, false)
				end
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
			refresh({ notify = true })
		end
	)
end

local function toggle_mute()
	awful.spawn.easy_async_with_shell(
		"pactl set-sink-mute @DEFAULT_SINK@ toggle >/dev/null 2>&1",
		function(_, _, _, exit_code)
			if exit_code ~= 0 then
				widget:set_text("♪n/a | ")
				return
			end
			refresh({ notify = true })
		end
	)
end

widget:buttons(gears.table.join(awful.button({}, 1, function()
	awful.spawn({ consts.terminal, "-e", "pulsemixer" })
end)))

local function start_subscribe()
	if subscribe_running then
		return
	end
	subscribe_running = true
	local ok, err = pcall(function()
		awful.spawn.with_line_callback("pactl subscribe", {
			stdout = function(line)
				if line and (line:match("sink") or line:match("server")) then
					refresh_debounced()
				end
			end,
			exit = function()
				subscribe_running = false
				gears.timer({
					timeout = 5,
					autostart = true,
					single_shot = true,
					callback = function()
						refresh()
						start_subscribe()
					end,
				})
			end,
		})
	end)
	if not ok then
		subscribe_running = false
		gears.timer({
			timeout = 5,
			autostart = true,
			single_shot = true,
			callback = start_subscribe,
		})
	end
end

refresh()
start_subscribe()

return {
	widget = widget,
	change = change,
	toggle_mute = toggle_mute,
}
