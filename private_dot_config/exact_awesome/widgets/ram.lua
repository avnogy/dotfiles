local gears = require("gears")
local helpers = require("helpers")

local widget = helpers.new_text_widget()

local function update()
	local ok = pcall(function()
		local v = helpers.read_meminfo()
		if not v then widget:set_text("RAM n/a | ") return end
		local total, free, buffers, cached, shmem, sreclaimable =
			v.MemTotal, v.MemFree, v.Buffers, v.Cached, v.Shmem, v.SReclaimable
		if not (total and free and buffers and cached and shmem and sreclaimable) then
			widget:set_text("RAM n/a | ")
			return
		end
		local used = total - free - buffers - cached - sreclaimable + shmem
		if used < 0 then widget:set_text("RAM n/a | ") return end
		widget:set_text(string.format("RAM %s | ", helpers.fmt_human(used * 1024, 1000)))
	end)
	if not ok then widget:set_text("RAM n/a | ") end
end

gears.timer({ timeout = 2, autostart = true, call_now = true, callback = update })
return widget
