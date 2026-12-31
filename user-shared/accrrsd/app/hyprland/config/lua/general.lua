hl.config({
  ecosystem = {
    no_update_news = true
  },
  misc = {
    force_default_wallpaper = -1,
    disable_hyprland_logo = false,
    always_follow_on_dnd = true,
    -- from HyprYou (hyprland-material-you)
    disable_splash_rendering = true,
    on_focus_under_fullscreen = 2, -- don't move focus to a fullscreen window
    enable_anr_dialog = true,      -- "not responding" dialog instead of hanging
    anr_missed_pings = 3,
    session_lock_xray = true,      -- for hyprlock (autologin + hyprlock)
    allow_session_lock_restore = true,
    -- left commented out on purpose (no wake from these):
    -- mouse_move_enables_dpms = true,
    -- key_press_enables_dpms = true,
  },
  dwindle = {
    preserve_split = true,
    smart_split = true,
    -- open new windows relative to the mouse cursor, not the active window,
    -- so they appear "where the cursor is" instead of beside the focused one
    use_active_for_splits = false
  },
  master = {
    new_status = "master",
    smart_resizing = true,
    drop_at_cursor = true
  },
  input = {
    kb_layout = "us,ru",
    -- grp:alt_shift_toggle removed: xkb intercepts all Alt+Shift combos at
    -- the input level. Layout switch moved to Alt+Tab press-bind in binds.lua.
    kb_options = "fkeys:basic_13-24",
    follow_mouse = 2,
    force_no_accel = 1
  },
  render = {
    direct_scanout = 0
  },
  general = {
    gaps_in = 14,
    -- 30 + 4 as border size
    gaps_out = 34,
    border_size = 4,
    resize_on_border = false,
    layout = "dwindle"
  },
  decoration = {
    rounding = 20,
    active_opacity = 0.9,
    inactive_opacity = 0.9,
    dim_inactive = false,
    dim_strength = 0.4,
    blur = {
      enabled = true,
      size = 8,
      passes = 4,
      new_optimizations = true
    }
  }
})

-- Animation curves (only the ones actually referenced by animations below)
hl.curve("liner", { type = "bezier", points = { {1, 1}, {1, 1} } })
hl.curve("smoothOut", { type = "bezier", points = { {0.5, 0}, {0.99, 0.99} } })
hl.curve("easeOutExpo", { type = "bezier", points = { {0.16, 1}, {0.3, 1} } })

-- Material 3 curves (from HyprYou)
hl.curve("md3_decel", { type = "bezier", points = { {0.05, 0.7}, {0.1, 1} } })
hl.curve("md3_accel", { type = "bezier", points = { {0.3, 0}, {0.8, 0.15} } })
hl.curve("softAcDecel", { type = "bezier", points = { {0.26, 0.26}, {0.15, 1} } })

-- Animations
-- window animations: matching HyprYou (popin 60%, MD3 curves)
hl.animation({ leaf = "windows", enabled = true, speed = 4, bezier = "md3_decel", style = "popin 60%" })
hl.animation({ leaf = "windowsIn", enabled = true, speed = 5, bezier = "md3_decel", style = "popin 60%" })
hl.animation({ leaf = "windowsOut", enabled = true, speed = 4, bezier = "md3_accel", style = "popin 60%" })
hl.animation({ leaf = "border", enabled = true, speed = 1, bezier = "liner" })
hl.animation({ leaf = "fade", enabled = true, speed = 3, bezier = "smoothOut" })

hl.animation({ leaf = "layersIn", enabled = true, speed = 8, bezier = "easeOutExpo", style = "slide" })
hl.animation({ leaf = "layersOut", enabled = true, speed = 6, bezier = "easeOutExpo", style = "slide" })
hl.animation({ leaf = "fadeLayersIn", enabled = true, speed = 8, bezier = "easeOutExpo" })
hl.animation({ leaf = "fadeLayersOut", enabled = true, speed = 6, bezier = "easeOutExpo" })

-- workspace animations (from HyprYou, were missing)
hl.animation({ leaf = "workspaces", enabled = true, speed = 4, bezier = "softAcDecel", style = "slidefade 35%" })
hl.animation({ leaf = "specialWorkspace", enabled = true, speed = 3, bezier = "md3_decel", style = "slidevert" })
