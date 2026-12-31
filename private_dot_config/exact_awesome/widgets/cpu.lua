local gears = require("gears")
local awful = require("awful")
local consts = require("consts")
local helpers = require("helpers")

local widget = helpers.new_text_widget()
local previous

local function update()
	local ok = pcall(function()
		local current = helpers.read_cpu_stats()
		if not current then previous = nil widget:set_text("CPU n/a% | ") return end
		if not previous then previous = current widget:set_text("CPU n/a% | ") return end

		local total, active = 0, 0
		for i = 1, 7 do
			total = total + (current[i] - previous[i])
		end
		for _, i in ipairs({ 1, 2, 3, 6, 7 }) do
			active = active + (current[i] - previous[i])
		end
		previous = current

		if total <= 0 or active < 0 or active > total then widget:set_text("CPU n/a% | ") return end
		widget:set_text(string.format("CPU %d%% | ", math.floor(100 * active / total)))
	end)
	if not ok then previous = nil widget:set_text("CPU n/a% | ") end
end

widget:buttons(gears.table.join(awful.button({}, 1, function()
	awful.spawn({ consts.terminal, "-e", "htop" })
end)))

gears.timer({ timeout = 1, autostart = true, call_now = true, callback = update })
return widget
