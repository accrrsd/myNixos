{ config, pkgs, lib, ... }:
let
  cfg = config.system-modules.rgbControl;

  restoreUserHome = config.users.users.${cfg.restoreUser}.home or "/home/${cfg.restoreUser}";

  # Re-applies the RGB settings every time the openrgb daemon (re)starts.
  # Runs as the desktop user because the matugen palette (~/.cache/matugen) and
  # the OpenRGB profiles (~/.config/OpenRGB) live in the user's home; the
  # `openrgb` CLI auto-connects to the root SDK server on 127.0.0.1:6742.
  restoreScript = pkgs.writeShellScript "openrgb-restore" ''
    export HOME="${restoreUserHome}"
    export PATH="/etc/profiles/per-user/${cfg.restoreUser}/bin:/run/current-system/sw/bin:$PATH"
    # XDG_RUNTIME_DIR only exists once the user session/lingering is up; the SDK
    # server is reached over TCP anyway, so this is best-effort. Resolve the UID
    # at runtime — the users.users.<name>.uid option is null at eval time (NixOS
    # assigns UIDs dynamically), which used to yield an empty "/run/user/".
    restore_user_uid=$(id -u ${cfg.restoreUser} 2>/dev/null)
    if [ -n "$restore_user_uid" ] && [ -d "/run/user/$restore_user_uid" ]; then
      export XDG_RUNTIME_DIR="/run/user/$restore_user_uid"
    fi

    # Wait for the SDK server to come up, up to ~15s, so we never fire colour
    # commands at a not-yet-listening server.
    i=0
    while [ "$i" -lt 30 ]; do
      if openrgb --list-devices >/dev/null 2>&1; then break; fi
      sleep 0.5
      i=$((i + 1))
    done

    # OpenRGB detects devices asynchronously AFTER the server started listening,
    # so colouring immediately can miss devices that are still enumerating —
    # they stay on their firmware defaults (often red). Poll the device count
    # until it is non-zero and unchanged for 3 consecutive checks (~30s cap).
    prev_count=""
    stable=0
    i=0
    while [ "$i" -lt 60 ] && [ "$stable" -lt 3 ]; do
      count=$(openrgb --list-devices 2>/dev/null | grep -c '^[0-9]')
      if [ "$count" -gt 0 ] && [ "$count" = "$prev_count" ]; then
        stable=$((stable + 1))
      else
        stable=0
      fi
      prev_count=$count
      sleep 1
      i=$((i + 1))
    done

    apply_colors() {
      case "${cfg.restoreMode}" in
        matugen)
          # Re-run matugen's own post-hook — the single source of truth that maps
          # the current wallpaper palette onto the devices.
          if [ -f "$HOME/.config/matugen/post-hook-scripts/openrgb.sh" ]; then
            bash "$HOME/.config/matugen/post-hook-scripts/openrgb.sh"
          fi
          ;;
        profile)
          openrgb --profile "${cfg.restoreProfile}"
          ;;
        none)
          ;;
      esac
    }

    apply_colors

    # Second pass after a short delay: catches stragglers that finished
    # enumerating after the first apply, and undoes any early reset done by
    # another daemon claiming the same devices (e.g. openrazer-daemon init).
    sleep 10
    apply_colors
  '';
in
{
  options.system-modules.rgbControl = {
    restoreMode = lib.mkOption {
      type = lib.types.enum [ "matugen" "profile" "none" ];
      default = "matugen";
      description = ''
        What to re-apply to the RGB devices every time openrgb (re)starts —
        on boot, after resume from suspend, and after a crash-restart.
          - matugen: re-run matugen's openrgb post-hook (current wallpaper palette).
          - profile: load an OpenRGB profile by name (see restoreProfile).
          - none:    do nothing.
      '';
    };

    restoreProfile = lib.mkOption {
      type = lib.types.str;
      default = "1";
      description = "OpenRGB profile name loaded when restoreMode = \"profile\".";
    };

    restoreUser = lib.mkOption {
      type = lib.types.str;
      default = "accrrsd";
      description = ''
        Desktop user whose matugen palette and OpenRGB config the restore uses.
        The restore service runs as this user; the openrgb SDK server itself runs
        as root and the CLI connects to it over localhost.
      '';
    };
  };

  config = {
    services.udev.packages = [
      pkgs.openrgb-with-all-plugins
      (pkgs.writeTextFile {
        name = "99-zz-lianli-razer-override";
        destination = "/etc/udev/rules.d/99-zz-lianli-razer-override.rules";
        text = ''
          # Prevent openrazer's razer_mount from hijacking the Lian Li case
          SUBSYSTEM=="hid", ATTRS{idVendor}=="1532", ATTRS{idProduct}=="0f13", RUN="/bin/sh -c 'true'"
        '';
      })
    ];

    # 1. Force the kernel to use standard hid-generic and avoid special driver initialization
    boot.kernelParams = [ "usbhid.quirks=0x1532:0x0f13:0x00400000" ];

    boot.kernelModules = [ "i2c-dev" ];
    hardware.i2c.enable = true;

    services.hardware.openrgb = {
      enable = true;
      package = pkgs.openrgb-with-all-plugins;
    };

    # After S3/S4 resume, OpenRGB's USB device handles can go stale: the service
    # stays "active" but the RGB controller is dead. Restart it on resume so the
    # devices are re-enumerated. That restart re-triggers openrgb-restore (via the
    # ExecStartPost below), which re-applies the RGB settings.
    environment.etc."systemd/system-sleep/50-openrgb-resume" = {
      text = ''
        #!/bin/sh
        case "$1" in
          post)
            /run/current-system/sw/bin/systemctl restart --no-block openrgb.service 2>/dev/null || true
            ;;
        esac
      '';
      mode = "0755";
    };

    # ExecStartPost re-applies the RGB settings on EVERY start of the daemon
    # (boot, resume-restart, crash-restart) — see openrgb-restore below. The
    # openrgb module's own restart policy (Restart=always, unlimited start
    # limit) is intentionally left untouched: this only adds the restore hook,
    # so there is no option conflict and hardware keeps retrying freely.
    systemd.services.openrgb.serviceConfig.ExecStartPost = [
      "${pkgs.systemd}/bin/systemctl start --no-block openrgb-restore.service"
    ];

    # Oneshot that re-applies the RGB settings (matugen palette or an OpenRGB
    # profile). Triggered by openrgb.service's ExecStartPost, so it is NOT part
    # of wantedBy — it runs exactly once per daemon start. Executed as the desktop
    # user because the palette/profiles live in that user's home.
    systemd.services.openrgb-restore = {
      description = "Re-apply RGB (matugen palette / OpenRGB profile) after openrgb starts";
      after = [ "openrgb.service" ];
      serviceConfig = {
        Type = "oneshot";
        User = cfg.restoreUser;
        ExecStart = "${restoreScript}";
      };
    };
  };
}