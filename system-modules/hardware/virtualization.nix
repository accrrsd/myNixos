{ pkgs, ... }:

{
  environment.systemPackages = with pkgs; [
    distrobox # multiple distros with zero loss
  ];

  # Enable Containerd
  virtualisation.containerd.enable = true;

  # Enable Docker
  virtualisation.docker = {
    enable = true;
    # rootless = {
    #   enable = true;
    #   setSocketVariable = true;
    #   daemon.settings.features.cdi = true;
    # };
  };
  # Docker group membership is configured per host (e.g. systems/<host>/users/default.nix).


  # VMware host (vmware-workstation package + vmware.host services/kernel
  # modules) moved out to hardware/vmware.nix — that module is deliberately
  # not imported; add it to a machine's imports to bring VMware back.


#   # Enable Podman
#   virtualisation.podman = {
#     enable = true;
#
#     # Create a `docker` alias for podman, to use it as a drop-in replacement
#     dockerCompat = true;
#     dockerSocket.enable = true;
#
#     # Required for containers under podman-compose to be able to talk to each other.
#     defaultNetwork.settings.dns_enabled = true;
#   };
#   environment.variables.DBX_CONTAINER_MANAGER = "podman";
#   users.extraGroups.podman.members = [ "<user>" ];
#
#   environment.systemPackages = with pkgs; [
#     nvidia-docker
#     # nerdctl
#
#     # firecracker
#     # firectl
#     # flintlock
#
#     distrobox
#     qemu
#
#     podman-compose
#     podman-tui
#
#     docker-compose
#     # lazydocker
#     # docker-credential-helpers
#   ];
}
