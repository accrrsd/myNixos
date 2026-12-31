{ lib, pkgs, ... }:

{
  networking.hostName = "accrrsd-pc-nix";
  system.stateVersion = "25.11";

  imports = [
    ../general.nix
    ./users

    ../../system-modules/hardware/nvidia.nix # gpu specific for pc
    # ../../system-modules/hardware/gpu-unlock.nix # disabled for now; tensor-core unlock, loads in initrd before nvidia binds - see module header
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
    ../../system-modules/app/sing-box.nix # local DNS proxy (MagicDNS for Google) for opencode - see module header
    ../../system-modules/app/searxng.nix # local SearXNG meta-search (127.0.0.1:8888, JSON API) for opencode MCP
    ../../system-modules/hardware/smooth-fonts.nix
    ../../system-modules/hardware/liquidctl.nix
    ../../system-modules/hardware/swap.nix # zram + swapfile + oomd (module was orphaned: imported nowhere)

    # wm and de
    ../../system-modules/app/hyprland.nix
    # ../../system-modules/app/niri.nix # disabled: Hyprland-only setup; re-enable to restore Niri (adds alacritty/grim/slurp back)
    # SDDM lavender greeter theme — dormant on the main config (SDDM disabled),
    # re-enabled by the kde-fallback specialisation as the Plasma display manager
    ../../system-modules/app/sddm/sddm.nix
  ];

  # pump speed controller
  system-modules.liquidctl.enable = true;
  system-modules.liquidctl.pumpSpeed = 60;

  # memory/swap: zram (priority 100) + 16 GiB /var/swapfile (priority 10) on top
  # of the swap partition from hardware-configuration.nix; also enables systemd-oomd.
  # memorySizeGB = real host RAM; drives the default zram memoryPercent (33% at 32 GiB).
  system-modules.swap = {
    enable = true;
    memorySizeGB = 32;
    enableZram = true;
  };

  # drawing tablet driver (OpenTabletDriver — https://opentabletdriver.net).
  # The nixpkgs module wires everything up:
  # - udev rules shipped by the package (TAG+="uaccess" -> the logged-in user
  #   gets hidraw access to supported tablets automatically, no extra groups);
  # - blacklists the kernel modules that conflict with it (wacom, hid-uclogic);
  # - enables hardware.uinput (needed for the virtual tablet device);
  # - installs the package system-wide (otd-daemon, otd-gui, otd CLI);
  # - runs otd-daemon as a systemd *user* service tied to
  #   graphical-session.target, which Hyprland activates on login.
  # Configure bindings/area after first launch: `otd-gui` (app menu entry).
  hardware.opentabletdriver.enable = true;

  # Don't block boot on NetworkManager-wait-online (~6s in systemd-analyze
  # blame): it waits for every NM connection to report "online" before the
  # boot continues. Nothing in this machine's boot critical chain needs the
  # network — secondary disks are mounted lazily via x-systemd.automount.
  # Scoped to this machine only; other hosts may rely on it at boot.
  systemd.services.NetworkManager-wait-online.enable = false;

  # override default kde
  services.desktopManager.plasma6.enable = false;

  # SDDM is the display manager ONLY for the kde-fallback specialisation (below).
  # The main config disables it and uses greetd + tuigreet instead. The lavender
  # theme module (system-modules/app/sddm/, imported above) stays dormant here.
  services.displayManager.sddm.enable = false;
  system-modules.sddm.enable = false;

  # greetd: autologin into Hyprland on the first greetd start of each boot; after
  # a logout (or session crash) greetd falls back to a tuigreet TUI that lets you
  # pick between the installed sessions (Hyprland / Niri) and log in. hyprlock
  # (exec-once in the Hyprland session, see lua/exec.lua) is the lock screen.
  services.greetd = {
    enable = true;
    # tuigreet is a TUI greeter: run greetd directly on tty1 so boot messages
    # don't interrupt it (the module adjusts the systemd unit accordingly).
    useTextGreeter = true;
    settings = {
      # greetd tracks "first start of the boot" via /run/greetd.run, so this
      # autologin runs once per boot and not after every logout.
      # start-hyprland (nixpkgs wrapper) validates the Nix runtime environment
      # and hands Hyprland a watchdog fd; launching Hyprland directly prints
      # "started without start-hyprland" and runs without the watchdog. The
      # absolute store path keeps it working regardless of the session PATH.
      initial_session = {
        command = "${pkgs.hyprland}/bin/start-hyprland";
        user = "accrrsd";
      };
      # shown whenever a session ends, so a different DE can be chosen;
      # --remember-session preselects the last one (cache dir /var/cache/tuigreet
      # is created by the greetd module for the greeter user).
      default_session = {
        command = "${lib.getExe pkgs.tuigreet} --time --remember-session";
        user = "greeter";
      };
    };
  };

  # default session for the display-manager machinery (assertion: must be a
  # known session name; "hyprland" comes from programs.hyprland)
  services.displayManager.defaultSession = "hyprland";

  # hyprlock: system wiring — package + PAM service + forced services.hypridle
  # (the systemd unit with ConditionEnvironment=WAYLAND_DISPLAY comes from the package;
  # it cannot be fully set up from home-manager — PAM and the unit are system-level).
  # Configs (hyprlock.conf, hypridle.conf) live in
  # user-shared/accrrsd/app/hyprlock — the HM module is already imported in users/.
  programs.hyprlock.enable = true;

  # create kde fallback option in boot manager: a full Plasma desktop served by
  # SDDM (lavender theme), for when the Hyprland/Niri stack breaks. greetd is
  # turned off here so it doesn't fight SDDM for tty1.
  specialisation.kde-fallback.configuration = {
    services.desktopManager.plasma6.enable = lib.mkForce true;
    programs.hyprland.enable = lib.mkForce false;
    programs.niri.enable = lib.mkForce false;
    # kde-fallback disables hyprland/niri -> only plasma is valid;
    # otherwise the nixpkgs defaultSession assertion (inherited "hyprland") fails.
    services.displayManager.defaultSession = lib.mkForce "plasma";
    # SDDM is the display manager for the fallback (greetd off -> no tty1 fight)
    services.greetd.enable = lib.mkForce false;
    services.displayManager.sddm.enable = lib.mkForce true;
    # re-activate the lavender greeter theme (disabled on the main config)
    system-modules.sddm.enable = lib.mkForce true;
    # greeter wallpaper passed into the theme module: the file is copied to
    # the store and baked into the generated theme.conf. Change this single
    # path to switch the fallback greeter background; remove the line (null)
    # to build the theme without a wallpaper.
    system-modules.sddm.background = ../../src/predefined-wallpaper/lavender-monoliths-and-blossoms.png;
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
          "x-gvfs-show"
        ];
      }
      # Windows data disk (dual-boot), auto-mounted on first access
      {
        uuid = "B07836FF7836C3BE";
        mountPoint = "/mnt/daniil";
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
          "x-gvfs-show"
        ];
      }
    ];
  };

  # for newer cards is better to have open, but if it cause errors - can be disabled to false (default)
  hardware.nvidia.open = true;

  # gpu-unlock: lifts the FP16/BF16/TF32 tensor-core rate cap on the 3070 Ti
  # (Ampere = upstream "stable" tier): up to ~2x tensor throughput, +25-55%
  # LLM prefill, +30-55% image gen; outputs bit-identical, gaming unchanged.
  # The module + generated firmware load from the initrd before nvidia binds
  # the card. After rebuilding: reboot, then check that the kernel log shows
  # `gpu_unlock: unlocked` (journalctl -k -b | grep gpu_unlock). See the
  # module header for details, options and verification.
  # system-modules.gpuUnlock.enable = true;

  # app image stuff
  programs.appimage.enable = true;
  programs.appimage.binfmt = true;
  programs.appimage.package = pkgs.appimage-run.override 
  {
    # torch moved to flake-modules/ai (install: nix profile install .../flake-modules/ai#torch)
    extraPkgs = pkgs: 
    [
      pkgs.icu
      pkgs.libxcrypt-legacy
      pkgs.python312
    ]; 
  };

  environment.systemPackages = with pkgs; [
    amneziawg-go # vpn
    (writeShellScriptBin "opencode-proxy" (builtins.readFile ../../scripts/QoL/opencode-proxy.sh))
    glib # provides bin/gio — Electron apps (Obsidian) spawn it for system trash; glib is otherwise only a transitive dep
    grim # Wayland screenshot tool; only consumer was the (now-disabled) Niri binds — candidate for removal
  ];

  # Enable firewall; open specific ports via networking.firewall.allowedTCPPorts
  # / allowedUDPPorts when needed for local dev services.
  networking.firewall.enable = true;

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