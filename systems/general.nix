{
  config,
  lib,
  pkgs,
  ...
}:

{
  imports = [
    ../system-modules/hardware/region.nix
    ../system-modules/hardware/sound.nix
    ../system-modules/hardware/networking.nix
    # printing.nix removed from defaults: no printer configured on any machine.
    # It also enabled avahi (mDNS) + cups-filters; re-add the import per-machine
    # if a printer ever shows up.
    ../system-modules/hardware/systemd.nix
    ../system-modules/hardware/keyboard-layout.nix
  ];

  services.gvfs.enable = lib.mkDefault true;
  services.udisks2.enable = lib.mkDefault true;

  services.xserver.enable = lib.mkDefault true;
  services.displayManager.sddm.enable = lib.mkDefault true;

  # use systemd as default loader
  # MUST BE OVERRIDEN IF YOU DONT HAVE UEFI
  boot.loader.systemd-boot.enable = lib.mkDefault true;
  boot.loader.efi.canTouchEfiVariables = lib.mkDefault true;
  
  boot.supportedFilesystems = [ "ntfs" ];

  # wayland fixes
  programs.xwayland.enable = lib.mkDefault true;

  xdg.portal = {
    enable = lib.mkDefault true;
    wlr.enable = lib.mkDefault true;
    config.common.default = lib.mkDefault "*";
  };

  networking.hostName = lib.mkDefault "default";
  system.stateVersion = lib.mkDefault "25.05";

  assertions = [
    {
      assertion = config.networking.hostName != "default";
      message = "Hostname must be overriden from default value";
    }
  ];

  # Enable nix-ld for running unpatched dynamic binaries
  # programs.nix-ld.enable = lib.mkDefault true;

  # example of usage default libraries
  # programs.nix-ld.libraries = with pkgs; []

  environment.systemPackages = with pkgs; [
    (writeShellScriptBin "nrebuild" (builtins.readFile ../scripts/QoL/smart-rebuild.sh))
    (writeShellScriptBin "hswitch" (builtins.readFile ../scripts/QoL/home-switch.sh))
    (writeShellScriptBin "nupdate" (builtins.readFile ../scripts/QoL/flake-update.sh))
    (writeShellScriptBin "nsearch" (builtins.readFile ../scripts/QoL/nix-search.sh))
    tree # use that command to get folder structure
    wget # donwload stuff from internet via command
    home-manager  # allows use home-manager command without rebuild-swtich. (to save some settings rebuild still needed, as home manager follow system wide pkgs)
    xdg-user-dirs # documents, wallpapers, etc folders.
    xdg-utils # stuff for xdg
    killall # analogue of pkill -f
    nix-index # indexes nix packages
    deadnix # nix unused code search
    statix # nix linter
    shellcheck # shell script linter
    ouch # universal zip and unzip without many deps (without winrar because it really heavy deps)
  ];

  # Default DE
  services.desktopManager.plasma6.enable = lib.mkDefault true;
  
  # OpenGL
  hardware.graphics.enable = lib.mkDefault true;

  # create nixos-editors group, must have to work with /nixos-config without sudo
  users.groups.nixos-editors = { };

  programs.firefox.enable = lib.mkDefault true;
  nixpkgs.config.allowUnfree = lib.mkDefault true;
  environment.etc."nixpkgs/config.nix".text = ''
    { allowUnfree = true; }
  '';
  security.polkit.enable = lib.mkDefault true;
  
  nix.settings.experimental-features = lib.mkDefault [
    "nix-command"
    "flakes"
  ];

  # xdg assosiation
  xdg.menus.enable = true;
  xdg.mime.enable = true;

  programs.xfconf.enable = lib.mkDefault true;
  programs.dconf.enable = true;

  programs.git = {
    enable = lib.mkDefault true;
    config.safe.directory = lib.mkDefault [ "/nixos-config" ];
    lfs.enable = lib.mkDefault true;
  };

  environment.sessionVariables = {
    HOSTNAME = config.networking.hostName;
  };
}