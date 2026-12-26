{ pkgs, ... }: 
{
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
  # devices are re-enumerated. system-sleep hooks are called as "$1 pre|post".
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

  # The openrgb module already sets Restart=always, but systemd's default start
  # rate limit (5 starts / 10s) can still leave the unit in "failed" state after
  # a crash loop. Disabling the limit guarantees it keeps auto-restarting.
  systemd.services.openrgb.unitConfig.StartLimitIntervalSec = 0;
}