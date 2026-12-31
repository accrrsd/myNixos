{ config, lib, pkgs, ... }:

let
  cfg = config.user-shared.hyprland;
  extractHere = pkgs.writeShellApplication {
    name = "thunar-extract-here";
    runtimeInputs = [ pkgs.ouch pkgs.coreutils ];
    text = builtins.readFile ./extract-here.sh;
  };
  copyPath = pkgs.writeShellApplication {
    name = "thunar-copy-path";
    runtimeInputs = [ pkgs.wl-clipboard ];
    text = builtins.readFile ./copy-path.sh;
  };
in {
  options.user-shared.hyprland = {
    useMatugen = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Use matugen theming";
    };

    terminal = lib.mkOption {
      type = lib.types.str;
      default = "kitty";
      description = "Terminal emulator used for context-menu actions like Thunar 'Open Terminal Here'";
    };
  };
  config = {

    home.packages = with pkgs; [
      # todo will be replaced by terminal stuff and quick open menu
      imv # photo viewer
      thunar # file manager
      mousepad # simple text editor
    ];

    dconf.settings = {
      # disable mousepad tabs
      "org/xfce/mousepad/preferences/window" = {
        opening-mode = "window";
      };
    };


    xdg.configFile."hypr/config-files".source = ./config;
    xdg.configFile."hypr/color-schemes".source = ./color-scheme;
    xdg.configFile."Thunar/uca.xml".text =
      builtins.replaceStrings
        [ "@terminal@" "@extract_here@" "@copy_path@" ]
        [ cfg.terminal "${extractHere}/bin/thunar-extract-here" "${copyPath}/bin/thunar-copy-path" ]
        (builtins.readFile ./thunar-uca.xml);

    # Hyprland >= 0.56 ships a native Lua config API; the old .conf (hyprlang)
    # scheme is legacy and has been removed. configType must stay "lua" so the
    # generated config is Lua and the require() calls below are valid.
    wayland.windowManager.hyprland.configType = "lua";

    wayland.windowManager.hyprland.extraConfig = ''
      ${lib.optionalString cfg.useMatugen "require('color-schemes/hypr-matugen')"}

      require("config-files/lua/env")
      require("config-files/lua/exec")
      require("config-files/lua/rules")
      require("config-files/lua/general")
      require("config-files/lua/vars")
      require("config-files/lua/submaps")
      require("config-files/lua/binds")
    '';
  };
}