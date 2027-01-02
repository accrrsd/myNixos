{ ... }:
{
  programs.tmux = {
    enable = true;
    prefix = "C-a";
    mouse = true;
    baseIndex = 1;
    escapeTime = 0;
    historyLimit = 50000;
    terminal = "tmux-256color";
    keyMode = "vi";

    extraConfig = ''
      # Start pane numbering at 1
      setw -g pane-base-index 1
      set -g renumber-windows on

      # Reload config: Ctrl+a r
      bind r source-file ~/.config/tmux/tmux.conf \; display-message "tmux reloaded"

      # Splits (open in current path)
      bind v split-window -h -c "#{pane_current_path}"
      bind h split-window -v -c "#{pane_current_path}"
      bind c new-window -c "#{pane_current_path}"
      bind t new-window -c "#{pane_current_path}"

      # Close pane / toggle fullscreen (matching Hyprland W / F)
      bind w kill-pane
      bind f resize-pane -Z

      # Pane focus with arrows (matching Hyprland)
      bind Up select-pane -U
      bind Down select-pane -D
      bind Left select-pane -L
      bind Right select-pane -R

      # Pane resize with Shift+Arrows
      bind -r S-Up resize-pane -U 5
      bind -r S-Down resize-pane -D 5
      bind -r S-Left resize-pane -L 5
      bind -r S-Right resize-pane -R 5

      # True color support (for foot/kitty)
      set -as terminal-features ",*:RGB"

      # Minimal transparent status bar
      set -g status-style "bg=default,fg=white"
      set -g status-left "[#S] "
      set -g status-right "%H:%M"
    '';
  };
}
