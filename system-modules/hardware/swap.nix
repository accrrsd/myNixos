{ config, lib, ... }:

let
  cfg = config.system-modules.swap;
  defaultZramPercent =
    if cfg.memorySizeGB < 4 then 100 else
    if cfg.memorySizeGB < 8 then 75 else
    if cfg.memorySizeGB < 16 then 60 else
    if cfg.memorySizeGB < 32 then 50 else
    33;
in
{
  options.system-modules.swap = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Enable (swap, zram) configuration.";
    };

    swapDisk = lib.mkOption {
      type = lib.types.path;
      default = "/var/lib/swapfile";
      description = ''
        Path to swap, prefer use hdd - wears out the SSD.
        Example: `/mnt/hdd/swapfile`.
      '';
    };

    size = lib.mkOption {
      type = lib.types.int;
      default = 16 * 1024; # 16 GiB
      description = "Swap file size in MiB (for hybernation and fallback)";
    };

    enableZram = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Enable zram (always has priority over swap)";
    };

    memorySizeGB = lib.mkOption {
      type = lib.types.ints.positive;
      default = 8;
      description = "Host RAM size in GiB used to compute default zramMemoryPercent.";
    };

    zramMemoryPercent = lib.mkOption {
      type = lib.types.int;
      default = defaultZramPercent;
      description = "Max RAM percent that zram can use (defaults based on memorySizeGB).";
    };
  };

  config = lib.mkIf cfg.enable (
    lib.mkMerge [
      {
        swapDevices = [
          {
            device = cfg.swapDisk;
            size = cfg.size;
            priority = 10;
          }
        ];
        systemd.oomd.enable = true;
      }

      (lib.mkIf cfg.enableZram {
        zramSwap.enable = true;
        zramSwap.memoryPercent = cfg.zramMemoryPercent;
        zramSwap.priority = 100;
      })
    ]
  );
}
