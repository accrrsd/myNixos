{ ... }:

{
  # VMware Workstation host — extracted from virtualization.nix: no machine
  # currently runs VMware VMs (the host option sat commented out while the
  # ~500MB package still landed in systemPackages for nothing).
  #
  # NOT imported by any machine config on purpose. To use VMware on a machine,
  # add ../../system-modules/hardware/vmware.nix to that machine's imports.
  # virtualisation.vmware.host.enable = true then pulls in the
  # vmware-workstation package, the vmmon/vmnet kernel modules and the host
  # services (authdlauncher, networks, usbarbitrator) declaratively.
  #
  # Note from the nixpkgs module docs: vmware-vmx can trigger kcompactd0 storms
  # via Transparent Hugepages — if that shows up on the host, add
  # boot.kernelParams = [ "transparent_hugepage=never" ] there.
  virtualisation.vmware.host.enable = true;
}