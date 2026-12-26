{ config, lib, pkgs, ... }:

let
  cfg = config.system-modules.sddm;

  # theme.conf is generated at build time. Keys are TOP-LEVEL (no [General]
  # section) so QSettings resolves them as bare property names. Two keys:
  #   backgroundOverride -> runtime override path (checked first, no rebuild)
  #   background         -> store-baked wallpaper, emitted ONLY when the caller
  #                         passes system-modules.sddm.background (null = omit)
  # NOTE: SDDM's ThemeConfig auto-injects `defaultBackground` = the value of
  # the `background` key (src/common/ThemeConfig.cpp), so an explicit
  # defaultBackground key would be clobbered — the runtime override therefore
  # uses a distinct key name, and Main.qml falls back to `background` on load
  # error instead of relying on defaultBackground.
  themeConf = pkgs.writeText "theme.conf" (
    "backgroundOverride=${cfg.runtimeBackground}\n"
    + lib.optionalString (cfg.background != null) "background=${cfg.background}\n"
  );

  # metadata.desktop must keep QtVersion=6: sddm's ThemeMetadata defaults to
  # Qt 5, whose greeter binary (sddm-greeter) does not exist in the nixpkgs
  # sddm wrapper (only sddm-greeter-qt6 does); without the key the daemon
  # rejects the theme and loads the embedded fallback.
  lavenderTheme = pkgs.stdenvNoCC.mkDerivation {
    pname = "sddm-lavender-theme";
    version = "1.0";

    src = ./theme;

    installPhase = ''
      runHook preInstall

      mkdir -p $out/share/sddm/themes/lavender
      install -m 644 metadata.desktop $out/share/sddm/themes/lavender/metadata.desktop
      install -m 644 Main.qml $out/share/sddm/themes/lavender/Main.qml
      install -m 644 ${themeConf} $out/share/sddm/themes/lavender/theme.conf

      runHook postInstall
    '';
  };
in
{
  options.system-modules.sddm = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Use the lavender SDDM greeter theme.";
    };

    background = lib.mkOption {
      type = lib.types.nullOr lib.types.path;
      default = null;
      description = ''
        Greeter background image, passed in by the caller (e.g. the
        kde-fallback specialisation in systems/accrrsd-pc-nix/default.nix).
        The path is copied to the store and baked into the generated
        theme.conf. When null (the default), the theme builds WITHOUT a
        background image and the greeter shows the dark fallback color from
        Main.qml; an image can still be dropped into runtimeBackground at
        runtime without a rebuild.
      '';
    };

    runtimeBackground = lib.mkOption {
      type = lib.types.str;
      default = "/var/lib/sddm/background.png";
      description = ''
        Background image path checked BEFORE defaultBackground. No rebuild
        needed: drop an image (PNG/JPEG) there (sudo; /var/lib/sddm is owned by sddm) and the
        greeter picks it up on the next login screen.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    environment.systemPackages = [ lavenderTheme ];
    # Plain priority (NOT mkDefault): plasma6 sets `mkDefault "breeze"` for this
    # option, and two mkDefaults of the same option conflict in the kde-fallback
    # specialisation (which enables plasma6). Normal priority lets lavender win there.
    services.displayManager.sddm.theme = "lavender";
  };
}
