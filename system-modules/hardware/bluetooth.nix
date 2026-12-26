{ config, lib, pkgs, ... }:
# =========================================================================
  # HOW TO FIND THE WINDOWS PARTITION:
  # Run: lsblk -o NAME,FSTYPE,SIZE,LABEL,UUID
  # Look for the main NTFS partition (usually the largest one, labeled OS/Windows).
  # Copy its UUID and use: "/dev/disk/by-uuid/<UUID>"
  # =========================================================================
    
let
  cfg = config.system-modules.bluetooth.syncWithWindows;

  sync-bt = pkgs.writeShellApplication {
    name = "sync-bt";
    runtimeInputs = with pkgs; [ chntpw coreutils systemd util-linux ]
      ++ lib.optionals (cfg.syncPackage != null) [ cfg.syncPackage ]
      ++ lib.optionals (cfg.syncPackage == null) [ uv ];
    text = ''
      if [ "$EUID" -ne 0 ]; then
        echo "Please run as root: sudo sync-bt"
        exit 1
      fi

      REAL_DEV=$(readlink -f "${cfg.windowsPartition}")
      EXISTING_MOUNT=$(findmnt -n -o TARGET -S "$REAL_DEV" | head -n 1 || true)

      if [ -n "$EXISTING_MOUNT" ]; then
        echo "Windows partition is already mounted at $EXISTING_MOUNT, using it..."
        MOUNT_DIR="$EXISTING_MOUNT"
      else
        MOUNT_DIR=$(mktemp -d)
        cleanup() {
          umount "$MOUNT_DIR" 2>/dev/null || true
          rmdir "$MOUNT_DIR" 2>/dev/null || true
        }
        trap cleanup EXIT

        echo "Mounting Windows partition (${cfg.windowsPartition})..."
        mount "${cfg.windowsPartition}" "$MOUNT_DIR"
      fi

      echo "Syncing Bluetooth pairing keys (Linux -> Windows)..."
      ${
        if cfg.syncPackage != null then ''
          "${lib.getExe cfg.syncPackage}" --win "$MOUNT_DIR" --sync-all -b
        '' else ''
          echo "[!] Warning: system-modules.bluetooth.syncWithWindows.syncPackage is not set." >&2
          echo "[!] Fallback runs PyPI package 'bt-dualboot==${cfg.btDualbootVersion}' via uvx as root." >&2
          read -r -p "Continue? [y/N] " reply
          case "$reply" in
            [yY]|[yY][eE][sS])
              uvx --from "bt-dualboot==${cfg.btDualbootVersion}" bt-dualboot --win "$MOUNT_DIR" --sync-all -b
              ;;
            *)
              echo "Aborted. Set syncPackage to a declarative derivation to avoid uvx as root." >&2
              exit 1
              ;;
          esac
        ''
      }

      echo "Done! Reboot into Windows to verify your devices reconnect automatically."
    '';
  };
in
{
  # =========================================================================
  # DUAL-BOOT BLUETOOTH SYNC CHEAT SHEET:
  # 1. Pair your Bluetooth device in Windows.
  #    (Note: Disable "Fast Startup" in Windows, otherwise Linux will
  #    refuse to mount the NTFS partition read-write).
  # 2. Boot into NixOS and pair the same device there.
  # 3. Run: sudo sync-bt
  #    (Backups are saved to /var/backup/bt-dualboot; you can delete them
  #    once you confirm Windows boots and Bluetooth works).
  # =========================================================================

  options.system-modules.bluetooth.syncWithWindows = {
    enable = lib.mkEnableOption "Bluetooth key sync with Windows (installs the sync-bt script)";

    windowsPartition = lib.mkOption {
      type = lib.types.str;
      example = "/dev/disk/by-uuid/1234567890ABCDEF";
      description = "Path to the Windows NTFS system partition (check with `lsblk -f`).";
    };

    syncPackage = lib.mkOption {
      type = lib.types.nullOr lib.types.package;
      default = null;
      description = ''
        Optional declarative bt-dualboot package (preferred over the uvx fallback).
        When null, sync-bt prompts for confirmation before running the pinned
        PyPI version via uvx as root.
      '';
    };

    btDualbootVersion = lib.mkOption {
      type = lib.types.str;
      default = "1.0.1";
      description = "Pinned bt-dualboot PyPI version used by the interactive uvx fallback.";
    };
  };

  config = {
    hardware.bluetooth = {
      enable = true;
      powerOnBoot = true;
      settings = {
        General = {
          # Enable battery level reporting (D-Bus experimental features)
          Experimental = true;
          # Speed up device reconnection
          FastConnectable = true;
        };
      };
    };

    # GUI manager (remove if using GNOME or KDE Plasma)
    services.blueman.enable = true;

    environment.systemPackages = with pkgs; [
      bluetuith # TUI manager (optional)
    ] ++ lib.optionals cfg.enable [
      sync-bt
    ];

    # Enable media control buttons on Bluetooth headphones.
    # bluez already ships its own mpris-proxy user unit and is part of
    # systemd.packages, so NixOS installs this definition as a drop-in
    # override on top of it. Setting serviceConfig.ExecStart here too would
    # duplicate ExecStart= and systemd would refuse the unit
    # ("more than one ExecStart= setting") — ExecStart comes from bluez's unit;
    # only ordering/restart overrides and wantedBy (for enablement) belong here.
    systemd.user.services.mpris-proxy = {
      description = "MPRIS proxy for Bluetooth media controls";
      after = [ "bluetooth.target" "network.target" "sound.target" ];
      wantedBy = [ "default.target" ];
      serviceConfig = {
        Restart = "on-failure";
        RestartSec = 2;
      };
    };
  };
}