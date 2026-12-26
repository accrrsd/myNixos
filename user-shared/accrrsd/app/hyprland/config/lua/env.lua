-- GTK_THEME forces dark theme for apps that don't read gsettings
hl.env("GTK_THEME", "adw-gtk3-dark")
hl.env("QT_QPA_PLATFORMTHEME", "qt6ct")

-- nvidia specific trash
hl.env("LIBVA_DRIVER_NAME", "nvidia")
hl.env("XDG_SESSION_TYPE", "wayland")
hl.env("GBM_BACKEND", "nvidia-drm")
hl.env("__GLX_VENDOR_LIBRARY_NAME", "nvidia")
hl.env("NVD_BACKEND", "direct")

-- fix flickering with electron
hl.env("ELECTRON_OZONE_PLATFORM_HINT", "auto")

-- desktop environments
hl.env("XDG_CURRENT_DESKTOP", "Hyprland")
hl.env("XDG_SESSION_DESKTOP", "Hyprland")
hl.env("GDK_BACKEND", "wayland,x11,*")
hl.env("QT_QPA_PLATFORM", "wayland;xcb")
hl.env("QT_AUTO_SCREEN_SCALE_FACTOR", "1")
hl.env("QT_WAYLAND_DISABLE_WINDOWDECORATION", "1")
hl.env("CLUTTER_BACKEND", "wayland")

-- Cursor theme/size: Hyprland >= 0.57 removed the cursor:size / cursor:theme
-- config options and reads these env vars instead; home.pointerCursor only
-- writes ~/.Xresources (X11-only, never read by Hyprland on Wayland).
-- Keep in sync with settings.nix and hyprconf/env.conf.
hl.env("XCURSOR_THEME", "Bibata-Modern-Classic")
hl.env("XCURSOR_SIZE", "20")
