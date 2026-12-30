local gears = require("gears")
local awful = require("awful")

local consts = require("consts")
local helpers = require("helpers")

local widget = helpers.new_text_widget()
local previous

local function update()
	local ok, _ = pcall(function()
		local current = helpers.read_cpu_stats()
		if not current then
			previous = nil
			widget:set_text("CPU n/a% | ")
			return
		end

		if not previous then
			previous = current
			widget:set_text("CPU n/a% | ")
			return
		end

		local current_total = 0
		local previous_total = 0
		for i = 1, 7 do
			current_total = current_total + current[i]
			previous_total = previous_total + previous[i]
		end

		local total_delta = current_total - previous_total
		local current_active = current[1] + current[2] + current[3] + current[6] + current[7]
		local previous_active = previous[1] + previous[2] + previous[3] + previous[6] + previous[7]
		local active_delta = current_active - previous_active

		previous = current

		if total_delta <= 0 or active_delta < 0 or active_delta > total_delta then
			widget:set_text("CPU n/a% | ")
			return
		end

		local percent = math.floor(100 * active_delta / total_delta)
		widget:set_text(string.format("CPU %s%% | ", tostring(percent)))
	end)

	if not ok then
		previous = nil
		widget:set_text("CPU n/a% | ")
	end
end

widget:buttons(gears.table.join(awful.button({}, 1, function()
	awful.spawn({ consts.terminal, "-e", "htop" })
end)))

gears.timer({
	timeout = 1,
	autostart = true,
	call_now = true,
	callback = update,
})

return widget
