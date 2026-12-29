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

    configType = lib.mkOption {
      type = lib.types.enum [ "lua" "hyprconf" ];
      default = "hyprconf";
      description = "Which config scheme to use"; 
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

    wayland.windowManager.hyprland.configType = cfg.configType;

    wayland.windowManager.hyprland.extraConfig = 
      lib.optionalString (cfg.configType == "lua") ''
        ${lib.optionalString cfg.useMatugen "require('color-schemes/hypr-matugen')"}

        require("config-files/lua/env")
        require("config-files/lua/exec")
        require("config-files/lua/rules")
        require("config-files/lua/general")
        require("config-files/lua/vars")
        require("config-files/lua/submaps")
        require("config-files/lua/binds")
      '' 
      +
      lib.optionalString (cfg.configType == "hyprconf") ''
        ${lib.optionalString cfg.useMatugen "source = ~/.config/hypr/color-schemes/hypr-matugen.conf"}

        source = ~/.config/hypr/config-files/hyprconf/env.conf
        source = ~/.config/hypr/config-files/hyprconf/exec.conf
        source = ~/.config/hypr/config-files/hyprconf/rules.conf
        source = ~/.config/hypr/config-files/hyprconf/general.conf
        source = ~/.config/hypr/config-files/hyprconf/vars.conf
        source = ~/.config/hypr/config-files/hyprconf/submaps.conf
        source = ~/.config/hypr/config-files/hyprconf/binds.conf
      '';
  };
}

