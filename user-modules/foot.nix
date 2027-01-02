{ lib, ... }:
{
  programs.foot = {
    enable = true;
  };

  # with blur yes, alpha 0.99 and alpha mode all - we allows foot use WM settings
  # for example blur from hyprland.
  # Note: since foot 1.28.0 the [colors] section was removed (deprecated in
  # 1.26.0) and replaced by [colors-dark]/[colors-light]; blur, alpha and
  # alpha-mode live in those sections, not in [main].
  xdg.configFile."foot/foot.ini".text = lib.mkDefault ''
    [main]
    include=~/.config/foot/foot-colors.ini
    font=monospace:size=11
    pad=4x4

    [colors-dark]
    blur=yes
    alpha=0.99
    alpha-mode=all
  '';
}
