{ lib, ... }:
{
  wayland.windowManager.sway = {
    enable = true;
    xwayland = true;
    config = {
      modifier = "Mod1"; # ALT, matches Hyprland vars.lua
      terminal = "foot";
      menu = "rofi -show drun";

      # Borders matching Hyprland general.lua (no titlebars);
      # outer gap equals inner gap so windows sit flush against screen edges
      bars = [ ];
      gaps = {
        inner = 14;
        outer = 14;
      };
      window = {
        border = 4;
        titlebar = false;
      };
      floating = {
        border = 4;
        titlebar = false;
      };

      input = {
        "type:keyboard" = {
          xkb_layout = "us,ru";
          xkb_options = "fkeys:basic_13-24";
        };
        "type:pointer" = {
          accel_profile = "flat";
        };
      };

      startup = [
        { command = "autotiling-rs"; }
        { command = "awww-daemon"; }
        { command = "sh -c 'wl-gammarelay-rs & sleep 2; busctl --user -- set-property rs.wl-gammarelay / rs.wl.gammarelay Temperature q 3850'"; }
        { command = "wl-clip-persist --clipboard regular"; }
        { command = "wl-paste --type text --watch cliphist store"; }
        { command = "wl-paste --type image --watch cliphist store"; }
      ];

      output = {
        "HDMI-A-1" = {
          mode = "5120x1440@144Hz";
          pos = "0 0";
          scale = "1";
        };
        "DP-3" = {
          mode = "3440x1440@144Hz";
          pos = "1100 -1440";
          scale = "1";
        };
      };

      # Empty so all bindings use `bindsym --to-code` in extraConfig below
      # (works regardless of active keyboard layout, e.g. Russian).
      keybindings = lib.mkForce { };
    };

    extraConfig = ''
      include colors.conf
      swaynag_command true

      # Mouse drag & resize like Hyprland (Ctrl+LMB move, Ctrl+RMB resize)
      floating_modifier Ctrl normal

      # Don't steal focus just by hovering (closer to Hyprland follow_mouse = 2)
      focus_follows_mouse no

      # Pin workspace 10 to DP-3 (matches Hyprland workspace_rule)
      workspace 10 output DP-3

      # Window rules (matching Hyprland rules.lua)
      for_window [title="^(Open File|Open|Save|Save As|Export|Import|Choose File|Rename)$"] floating enable, move position center
      for_window [app_id="xdg-desktop-portal-gtk"] floating enable, move position center
      for_window [class="Xdg-desktop-portal-gtk"] floating enable, move position center
      for_window [title="^(AmneziaVPN)$"] floating enable, move position center
      for_window [class="^(steam_app_.*)$"] floating enable, move position center
      for_window [title="^(.*\(DEBUG\))$"] floating enable

      # Global keybindings (matching Hyprland binds.lua)
      bindsym --to-code Mod1+q exec foot
      bindsym --to-code Mod1+w kill
      bindsym --to-code Mod1+e exec thunar
      bindsym --to-code Mod1+t floating toggle
      bindsym --to-code Mod1+space exec rofi -show drun
      bindsym --to-code Mod1+b exec firefox
      bindsym --to-code Mod1+v exec clipboard-picker
      bindsym --to-code Mod1+period exec emoji-picker

      # Screenshots
      bindsym --to-code Print exec grim -g "$(slurp)" - | wl-copy
      bindsym --to-code Mod1+Print exec grim - | wl-copy
      bindsym --to-code Mod1+Shift+Print exec grim -o "$(swaymsg -t get_outputs | jq -r '.[] | select(.focused) | .name')" - | wl-copy

      # Layout switch on Alt+Tab
      bindsym --to-code Mod1+Tab exec swaymsg input type:keyboard xkb_switch_layout next

      # Window manipulation
      bindsym --to-code Mod1+f fullscreen toggle
      bindsym --to-code Mod1+p sticky toggle
      bindsym --to-code Mod1+y layout toggle split
      bindsym --to-code Mod1+s layout toggle tabbed split

      # Change window focus
      bindsym --to-code Mod1+Up focus up
      bindsym --to-code Mod1+Right focus right
      bindsym --to-code Mod1+Down focus down
      bindsym --to-code Mod1+Left focus left

      # Window movement
      bindsym --to-code Mod1+Shift+Left move left
      bindsym --to-code Mod1+Shift+Down move down
      bindsym --to-code Mod1+Shift+Up move up
      bindsym --to-code Mod1+Shift+Right move right

      # Switch workspaces
      bindsym --to-code Mod1+1 workspace number 1
      bindsym --to-code Mod1+2 workspace number 2
      bindsym --to-code Mod1+3 workspace number 3
      bindsym --to-code Mod1+4 workspace number 4
      bindsym --to-code Mod1+5 workspace number 5
      bindsym --to-code Mod1+6 workspace number 6
      bindsym --to-code Mod1+7 workspace number 7
      bindsym --to-code Mod1+8 workspace number 8
      bindsym --to-code Mod1+9 workspace number 9
      bindsym --to-code Mod1+0 workspace number 10

      # Move window to workspace and follow
      bindsym --to-code Mod1+Shift+1 move container to workspace number 1; workspace number 1
      bindsym --to-code Mod1+Shift+2 move container to workspace number 2; workspace number 2
      bindsym --to-code Mod1+Shift+3 move container to workspace number 3; workspace number 3
      bindsym --to-code Mod1+Shift+4 move container to workspace number 4; workspace number 4
      bindsym --to-code Mod1+Shift+5 move container to workspace number 5; workspace number 5
      bindsym --to-code Mod1+Shift+6 move container to workspace number 6; workspace number 6
      bindsym --to-code Mod1+Shift+7 move container to workspace number 7; workspace number 7
      bindsym --to-code Mod1+Shift+8 move container to workspace number 8; workspace number 8
      bindsym --to-code Mod1+Shift+9 move container to workspace number 9; workspace number 9
      bindsym --to-code Mod1+Shift+0 move container to workspace number 10; workspace number 10

      # Move window to workspace silently
      bindsym --to-code Mod1+Ctrl+Shift+1 move container to workspace number 1
      bindsym --to-code Mod1+Ctrl+Shift+2 move container to workspace number 2
      bindsym --to-code Mod1+Ctrl+Shift+3 move container to workspace number 3
      bindsym --to-code Mod1+Ctrl+Shift+4 move container to workspace number 4
      bindsym --to-code Mod1+Ctrl+Shift+5 move container to workspace number 5
      bindsym --to-code Mod1+Ctrl+Shift+6 move container to workspace number 6
      bindsym --to-code Mod1+Ctrl+Shift+7 move container to workspace number 7
      bindsym --to-code Mod1+Ctrl+Shift+8 move container to workspace number 8
      bindsym --to-code Mod1+Ctrl+Shift+9 move container to workspace number 9
      bindsym --to-code Mod1+Ctrl+Shift+0 move container to workspace number 10

      # Exit sway
      bindsym --to-code Mod1+Shift+e exec swaymsg exit
    '';
  };
}
