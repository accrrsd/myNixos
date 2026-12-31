{ config, lib, pkgs, ... }:

{
  # Load nvidia driver for Xorg and Wayland
  services.xserver.videoDrivers = lib.mkDefault ["nvidia"];
  nixpkgs.config.nvidia.acceptLicense = true;

  # Enable access to nvidia from containers (Docker, Podman)
  hardware.nvidia-container-toolkit.enable = lib.mkDefault true;
  environment.systemPackages = with pkgs; [
    # allow use nvdec/nvenc encoders
    nvidia-vaapi-driver
  ];

  hardware.nvidia = {
    # Modesetting is required.
    modesetting.enable = lib.mkDefault true;
    open = lib.mkDefault false;
    nvidiaSettings = lib.mkDefault true;
    package = lib.mkDefault config.boot.kernelPackages.nvidiaPackages.stable;

    # VRAM save/restore across suspend (FBSR). Enabled before as the documented
    # fix for wake-from-sleep failures, but it makes suspend require reserving
    # space for a full-VRAM snapshot: when VRAM/RAM is already full (a local LLM
    # holding ~7.5/8 GiB VRAM), NVIDIA aborts suspend with "FBSR: could not
    # reserve space for video memory preservation" and the machine never sleeps.
    # Disabled so suspend works under load; trade-off is VRAM is not preserved
    # across suspend, so GPU workloads (the LLM) must restart after resume.
    # Re-enable only if heavy GPU work is stopped before sleeping.
    powerManagement.enable = false;
  };

  # Explicitly disable FBSR (VRAM save/restore across suspend). Setting
  # powerManagement.enable = false alone only omits the modprobe option, so
  # NVIDIA Open driver 620.x falls back to its own default
  # (PreserveVideoMemoryAllocations=2 / AUTO) and still aborts suspend with
  # "NVRM: FBSR: could not reserve space for video memory preservation".
  boot.extraModprobeConfig = ''
    options nvidia NVreg_PreserveVideoMemoryAllocations=0
  '';

  # Workaround for nixpkgs#463645 (nvidia-container-toolkit >= 1.18): the unit's
  # blocking ExecStartPre (udevadm settle) circular-waits with the nvidia udev
  # rule that restarts this service -> ~60s added to every boot. Dropping it lets
  # the generator run right after modules load (~1s).
  # https://github.com/NixOS/nixpkgs/issues/463645
  systemd.services.nvidia-container-toolkit-cdi-generator = lib.mkIf config.hardware.nvidia-container-toolkit.enable {
    serviceConfig.ExecStartPre = lib.mkForce [];
    after = [ "systemd-modules-load.service" ];
    wants = [ "systemd-modules-load.service" ];
  };
}



    # Nvidia power management. Experimental, and can cause sleep/suspend to fail.
    # Enable this if you have graphical corruption issues or application crashes after waking
    # up from sleep. This fixes it by saving the entire VRAM memory to /tmp/ instead
    # of just the bare essentials.
    # (moved into the hardware.nvidia set above as powerManagement.enable = lib.mkDefault true)

    # Fine-grained power management. Turns off GPU when not in use.
    # Experimental and only works on modern Nvidia GPUs (Turing or newer).
    # powerManagement.finegrained = true;

    # Dynamic Boost. It is a technology found in NVIDIA Max-Q design laptops with RTX GPUs.
    # It intelligently and automatically shifts power between
    # the CPU and GPU in real-time based on the workload of your game or application.
    # dynamicBoost.enable = lib.mkForce true;

    # Use the NVidia open source kernel module (not to be confused with the
    # independent third-party "nouveau" open source driver).
    # Support is limited to the Turing and later architectures. Full list of
    # supported GPUs is at:
    # https://github.com/NVIDIA/open-gpu-kernel-modules#compatible-gpus
    # Only available from driver 515.43.04+
    

    # Enable the Nvidia settings menu,
  	# accessible via `nvidia-settings`.
    

    # Optionally, you may need to select the appropriate driver version for your specific GPU.
    

    # Nvidia Optimus PRIME. It is a technology developed by Nvidia to optimize
    # the power consumption and performance of laptops equipped with their GPUs.
    # It seamlessly switches between the integrated graphics,
    # usually from Intel, for lightweight tasks to save power,
    # and the discrete Nvidia GPU for performance-intensive tasks.
  	#  prime = {
  	# 	offload = {
  	# 		enable = true;
  	# 		enableOffloadCmd = true;
  	# 	};
  	#
  	# 	# FIXME: Change the following values to the correct Bus ID values for your system!
  	#    # More on "https://wiki.nixos.org/wiki/Nvidia#Configuring_Optimus_PRIME:_Bus_ID_Values_(Mandatory)"
  	# 	nvidiaBusId = "PCI:0:0:0";
  	# 	intelBusId = "PCI:0:0:0";
  	# };

    # NixOS specialization named 'nvidia-sync'. Provides the ability
    # to switch the Nvidia Optimus Prime profile
    # to sync mode during the boot process, enhancing performance.
    # specialisation = {
    #   nvidia-sync.configuration = {
    #     system.nixos.tags = [ "nvidia-sync" ];
    #     hardware.nvidia = {
    #       powerManagement.finegrained = lib.mkForce false;
    #
    #       prime.offload.enable = lib.mkForce false;
    #       prime.offload.enableOffloadCmd = lib.mkForce false;
    #
    #       prime.sync.enable = lib.mkForce true;
    #     };
    #   };
    # };