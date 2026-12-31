# gpu-unlock — boot-time unlock of the tensor-core rate cap on GeForce RTX
# 20/30/40 cards (upstream: https://github.com/Zagitta/gpu-unlock).
#
# NVIDIA ships GeForce cards with FP16/BF16/TF32 tensor math (FP32 accumulate)
# capped to half rate; the same silicon sold as RTX A-series/pro cards runs at
# full speed. This module packages upstream v2.0.0, which lifts the cap at
# boot: a small kernel module runs in the initrd — before the nvidia driver can
# bind the card — and writes the full-rate speed selectors (SS0=0x88888888,
# SS1=0x8) through a privilege-level-mask override, then FLR-resets the card.
# No patched driver, no VBIOS flash, nothing to redo on driver updates.
# Outputs are bit-identical; gaming/FP32 CUDA are unaffected; throttling and
# power management stay intact.
#
# Expected gains (upstream benchmarks, RTX 30-class): up to ~+80% dense BF16
# GEMM, +25-55% LLM prefill, +25-50% fine-tuning, +30-55% image generation.
#
# Supported: Ampere (RTX 30 — upstream "stable" tier, includes the 3070 Ti),
# Ada (RTX 40) and Turing (RTX 20) as "experimental". Blackwell (RTX 50) is
# not supported.
#
# What this module bundles (everything builds from pinned sources):
#   1. gpuUnlockFirmware — runs upstream's extractor scripts over the pinned
#      NVIDIA 610.43.03 archives to generate the booter/GSP firmware blobs the
#      module needs (lib/firmware/gpu-unlock/610.43.03/*.bin). Nothing from
#      the NVIDIA archives is executed; the bytes are only read out.
#   2. gpuUnlockModule — the out-of-tree kernel module, compiled against the
#      system kernel like any other nixpkgs external-module package.
#   3. Initrd wiring — firmware into the initrd, the module into the module
#      closure, and a systemd initrd service that modprobes it strictly before
#      udev/modules-load can bind a GPU driver.
#   4. Kernel command line — gpu_unlock.targets=... is the module's opt-in;
#      without it the module is a no-op.
#
# Verify after a reboot:
#   journalctl -k -b | grep gpu_unlock    # expect "...: gpu_unlock: unlocked"
#   cat /sys/module/gpu_unlock/parameters/targets
#
# Notes:
#   - The unlock happens before any driver binds and is driver-agnostic, but
#     hosts here run the OPEN nvidia kernel module (hardware.nvidia.open);
#     if benchmarks ever show no gain, retry with hardware.nvidia.open=false.
#   - Suspend to RAM powers the card off and resets the selectors; the `resume`
#     option below re-runs the unlock after resume (~+1s). Hibernation is NOT
#     covered upstream — after hibernate the card stays capped until reboot.
#   - Firmware bytes are under NVIDIA's own terms (upstream firmware/NOTICE.md,
#     shipped inside the firmware package); personal local use is the declared
#     delivery target. The module source itself is GPL-2.0.
#
# Updating: bump `rev`/`hash` here (upstream VERSION and main.c MODULE_VERSION
# must agree with it). If upstream bumps the pinned NVIDIA version (Makefile
# `NV :=`), update both download URLs and their sha256 — the current pins live
# in the upstream PKGBUILD and firmware/fetch_artifacts.py.

{ config, lib, pkgs, ... }:

let
  cfg = config.system-modules.gpuUnlock;

  kernel = config.boot.kernelPackages.kernel;

  # Upstream source: the kernel module plus the firmware extractor scripts.
  src = pkgs.fetchFromGitHub {
    owner = "Zagitta";
    repo = "gpu-unlock";
    rev = "7eb51bccae0a0b7e599e084d971170e9a1e82d0c"; # v2.0.0
    hash = "sha256-1KD/J1S1uyI5GGoTwQ1cU/sXeEKlG54exSvi6U+j73M=";
  };

  # Firmware inputs pinned by upstream (Makefile: NV := 610.43.03). Hashes
  # from the upstream PKGBUILD; fetched once, cached, never executed.
  nvidiaKernelSource = pkgs.fetchurl {
    url = "https://download.nvidia.com/XFree86/NVIDIA-kernel-module-source/NVIDIA-kernel-module-source-610.43.03.tar.xz";
    hash = "sha256-fhGJI8eiPtw2EU1jJzpG4+BOmvmGlaQiA+esLf6fwdw=";
  };
  nvidiaInstaller = pkgs.fetchurl {
    url = "https://download.nvidia.com/XFree86/Linux-x86_64/610.43.03/NVIDIA-Linux-x86_64-610.43.03-no-compat32.run";
    hash = "sha256-4IRFHbcwpt8p09dPZVdJxNI248lF99lLUgXoQxj+L5A=";
  };

  # Generates the firmware blobs from the pinned inputs, laid out exactly like
  # upstream's install-firmware target: lib/firmware/gpu-unlock/610.43.03/*.bin
  # — the prefix the kernel module requests at runtime (recipes.h GU_FW_*).
  # The extractors need python3 (stdlib only) and zstd (installer payload);
  # tar/xz ship with the stdenv build environment (there is no pkgs.tar
  # attribute — GNU tar is already on PATH). The .run is symlinked, not
  # copied — it is only read from.
  gpuUnlockFirmware = pkgs.stdenv.mkDerivation {
    pname = "gpu-unlock-firmware";
    version = "2.0.0+610.43.03";

    inherit src;

    nativeBuildInputs = [
      pkgs.python3
      pkgs.zstd
    ];

    # The .bin assets are data (gsp_*.bin are ELFs the module parses itself);
    # never strip or rewrite them.
    dontStrip = true;
    dontPatchELF = true;

    buildPhase = ''
      runHook preBuild
      mkdir -p inputs assets assets.src
      ln -s ${nvidiaKernelSource} inputs/NVIDIA-kernel-module-source-610.43.03.tar.xz
      ln -s ${nvidiaInstaller} inputs/NVIDIA-Linux-x86_64-610.43.03-no-compat32.run
      tar -xf inputs/NVIDIA-kernel-module-source-610.43.03.tar.xz -C assets.src
      python3 firmware/extract_gsp.py \
        "$(realpath inputs/NVIDIA-Linux-x86_64-610.43.03-no-compat32.run)" assets
      python3 firmware/extract_boot_assets.py \
        assets.src/NVIDIA-kernel-module-source-610.43.03 assets
      runHook postBuild
    '';

    installPhase = ''
      runHook preInstall
      install -Dm644 -t $out/lib/firmware/gpu-unlock/610.43.03 assets/*.bin
      # Provenance, mirroring upstream's install-firmware/install-licenses.
      install -Dm644 assets/NVIDIA-LICENSE \
        $out/share/licenses/gpu-unlock-firmware/NVIDIA-LICENSE
      install -Dm644 firmware/NOTICE.md \
        $out/share/licenses/gpu-unlock-firmware/NOTICE.md
      runHook postInstall
    '';

    meta.description =
      "NVIDIA 610.43.03 booter/GSP firmware assets generated for gpu-unlock";
  };

  # The kernel module, built against the system kernel with the same flags
  # nixpkgs uses for external module packages (virtualbox guest additions,
  # rtl8814au, ...): kernelModuleMakeFlags carries KBUILD_OUTPUT/DEPMOD/
  # INSTALL_MOD_STRIP. Installed as an "extra" module for
  # boot.extraModulePackages.
  gpuUnlockModule = pkgs.stdenv.mkDerivation {
    pname = "gpu-unlock-module";
    version = "2.0.0";

    inherit src;

    nativeBuildInputs = kernel.moduleBuildDependencies;

    buildPhase = ''
      runHook preBuild
      make -C ${kernel.dev}/lib/modules/${kernel.modDirVersion}/build \
        M="$PWD/kernel/gpu_unlock" \
        ${lib.escapeShellArgs config.boot.kernelPackages.kernelModuleMakeFlags} \
        modules
      runHook postBuild
    '';

    installPhase = ''
      runHook preInstall
      make -C ${kernel.dev}/lib/modules/${kernel.modDirVersion}/build \
        M="$PWD/kernel/gpu_unlock" \
        ${lib.escapeShellArgs config.boot.kernelPackages.kernelModuleMakeFlags} \
        INSTALL_MOD_PATH="$out" INSTALL_MOD_DIR=extra \
        modules_install
      runHook postInstall
    '';

    meta.description =
      "gpu_unlock kernel module: pre-driver tensor-core unlock for GeForce RTX 20/30/40";
    meta.license = lib.licenses.gpl2Only;
  };
in
{
  options.system-modules.gpuUnlock = {
    enable = lib.mkEnableOption ''
      gpu-unlock: lift the FP16/BF16/TF32 tensor-core rate cap on GeForce RTX
      20/30/40 cards at boot, before the nvidia driver binds. Needs a supported
      card (RTX 3070 Ti: yes — upstream "stable" tier). See the module header.
    '';

    targets = lib.mkOption {
      type = lib.types.str;
      default = "all";
      description = ''
        Value of the gpu_unlock.targets kernel parameter: "all" unlocks every
        supported unbound card, or comma-separated PCI addresses exactly as
        `lspci -D` prints them (e.g. "0000:01:00.0") to limit the unlock to
        specific cards. Entries that are not supported cards are logged and
        ignored by the module.
      '';
    };

    resume = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = ''
        Re-run the unlock after resume from suspend-to-RAM, which powers the
        card off and resets the speed selectors (upstream default; costs about
        a second on resume). Set to false to pass gpu_unlock.resume=0 instead —
        the card then stays at the capped rate until the next reboot. Note:
        hibernation is not covered either way (upstream limitation).
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    # 1. Firmware: merged into the system firmware path and copied into the
    #    initrd. The module's MODULE_FIRMWARE() declarations make the initrd
    #    closure scan pick the files up; extraFirmwarePaths is a
    #    belt-and-suspenders cover for the whole gpu-unlock/ tree.
    hardware.firmware = [ gpuUnlockFirmware ];
    boot.initrd.extraFirmwarePaths = [ "gpu-unlock" ];

    # 2. Kernel module: joins the system module tree and the initrd module
    #    closure. The module registers no PCI device table, so nothing autoloads
    #    it — the initrd service below is the only thing that loads it.
    boot.extraModulePackages = [ gpuUnlockModule ];
    boot.initrd.availableKernelModules = [ "gpu_unlock" ];

    # 3. Opt-in via the kernel command line; the module is a no-op without it.
    boot.kernelParams = [ "gpu_unlock.targets=${cfg.targets}" ]
      ++ lib.optional (!cfg.resume) "gpu_unlock.resume=0";

    # 4. Load in the initrd strictly before udev/modules-load can bind a GPU
    #    driver — once nvidia (or anything else) claims the card, the unlock is
    #    refused until a cold reboot.
    boot.initrd.systemd.services.gpu-unlock = {
      description = "Unlock NVIDIA tensor cores (gpu-unlock) before any GPU driver binds";
      wantedBy = [ "initrd.target" ];
      before = [
        "systemd-udevd.service"
        "systemd-modules-load.service"
      ];
      unitConfig.DefaultDependencies = false;
      serviceConfig = {
        Type = "oneshot";
        ExecStart = "${pkgs.kmod}/bin/modprobe gpu_unlock";
        RemainAfterExit = true;
      };
    };
  };
}