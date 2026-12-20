{ lib, pkgs, ... }:

{
  networking.hostName = "accrrsd-pc-nix";
  system.stateVersion = "25.11";

  imports = [
    ../general.nix
    ./users

    ../../system-modules/hardware/nvidia.nix # gpu specific for pc
    ../../system-modules/hardware/disk-mount.nix # multiple disks
    ../../system-modules/hardware/virtualization.nix # docker stuff
    ../../system-modules/hardware/bluetooth.nix # to use bluetooth config - check this file

    # system-wide apps and settings
    ../../system-modules/app/steam.nix
    ../../system-modules/app/razer-peripherals.nix
    ../../system-modules/app/rgb-control.nix
    ../../system-modules/app/zsh.nix
    # ../../system-modules/app/clash-verge.nix # clash vpn

    ../../system-modules/app/zapret-discord-youtube.nix
    ../../system-modules/hardware/smooth-fonts.nix
    ../../system-modules/hardware/liquidctl.nix

    # wm and de
    ../../system-modules/app/hyprland.nix
    ../../system-modules/app/niri.nix
  ];

  # pump speed controller
  system-modules.liquidctl.enable = true;
  system-modules.liquidctl.pumpSpeed = 60;

  # override default kde
  services.desktopManager.plasma6.enable = false;

  # create kde fallback option in boot manager
  specialisation.kde-fallback.configuration = {
    services.desktopManager.plasma6.enable = lib.mkForce true;
    programs.hyprland.enable = lib.mkForce false;
    programs.niri.enable = lib.mkForce false;
  };

  system-modules.bluetooth.syncWithWindows = {
    enable = true;
    windowsPartition = "/dev/disk/by-uuid/B07836FF7836C3BE";
  };
  
  boot.kernelParams = [
    "nvidia.NVreg_ValidateModes=0"
    "nvidia.NVreg_EnableModeValidation=1"
  ];

  # dual boot, read: https://search.nixos.org/options?channel=unstable&show=boot.loader.systemd-boot.windows.%3Cname%3E.efiDeviceHandle
  boot.loader.systemd-boot = {
    edk2-uefi-shell.enable = true;
    windows."0_Windows".efiDeviceHandle = "HD1c";
    # dont need too many configurations
    configurationLimit = 5;
  };

  # with windows dualboot sometimes disk can be locked. You can unlock it with:
  # instead of /dev/sdb1 can be OR OTHER DISK STUFF
  # check disks through lsblk -f
  # nix-shell -p ntfs3g --run "sudo umount /dev/sda1; sudo ntfsfix -d /dev/sda1; sudo systemctl restart mnt-hdd1.automount"
  # if busy - do sudo nix-shell -p psmisc --run "fuser -v /dev/sda1;" and 

  # for ntfs-3g "force" called "remove_hiberfile"

  system-modules.diskMount = {
    enable = true;
    disks = [
      {
        uuid = "0670796770795DFD";
        mountPoint = "/mnt/hdd1";
        fsType = "ntfs3"; 
        options = [ 
          "nofail" 
          "x-systemd.automount"
          "nohidden"
          "force"
          "gid=100"       
          "uid=1000"
          "fmask=0000"    
          "dmask=0000"
          "iocharset=utf8"
        ];
      }
    ];
  };

  # for newer cards is better to have open, but if it cause errors - can be disabled to false (default)
  hardware.nvidia.open = true;

  # app image stuff
  programs.appimage.enable = true;
  programs.appimage.binfmt = true;
  programs.appimage.package = pkgs.appimage-run.override 
  {
    extraPkgs = pkgs: 
    [
      pkgs.icu
      pkgs.libxcrypt-legacy
      pkgs.python312
      pkgs.python312Packages.torch
    ]; 
  };

  environment.systemPackages = with pkgs; [
    amneziawg-go # vpn
  ];

  # disable firewall for debug and coding stuff
  networking.firewall.enable = false;

  # use flake flatpak for declarative system-wide packages
  services.flatpak.enable = true;
  services.flatpak.remotes = [{ name = "flathub"; location = "https://flathub.org/repo/flathub.flatpakrepo";}];
  services.flatpak.packages = [
    # you can use flatseal to allow usage of /mnt/ files
    # flatpak access settings
    "com.github.tchx84.Flatseal"
    # also can be used as home module - check accrrsd-pc-nix/accrrsd user
  ];

  # obs with good codec
  programs.obs-studio.enable = true;
  programs.obs-studio.package = (pkgs.obs-studio.override {
    cudaSupport = true;
  });
}