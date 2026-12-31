-- Parse Matugen colors.conf and apply to border colors
local colors = {}
local colors_file = os.getenv("HOME") .. "/.config/hypr/colors.conf"
local file = io.open(colors_file, "r")

if file then
    for line in file:lines() do
        -- Match lines of form: $name = value
        local name, val = line:match("^%$([%w_]+)%s*=%s*(.-)%s*$")
        if name and val then
            colors[name] = val
        end
    end
    file:close()
end

-- Borders use your preferred matugen tokens; workspace background falls back
-- to the darkest surface token (from HyprYou).
hl.config({
    general = {
        ["col.inactive_border"] = colors.background or "rgba(1a1a1aff)",
        ["col.active_border"] = colors.inverse_primary or "rgba(ffffffff)"
    },
    misc = {
        ["background_color"] = colors.surface_container_lowest or "rgba(1e1e1eff)"
    }
})
