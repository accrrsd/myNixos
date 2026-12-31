{ lib, ... }:

{
  networking.networkmanager.enable = lib.mkDefault true;

  # NetworkManager enables ModemManager by default (mkDefault true) for WWAN
  # modems. No machine of ours has a cellular modem, so the service is dead
  # weight (dbus-activated, never starts without one). Disabling keeps the
  # closure and the unit list clean; NetworkManager for WiFi/Ethernet is
  # unaffected.
  networking.modemmanager.enable = false;
  services.openssh = {
    enable = lib.mkDefault true;
    settings = {
      PasswordAuthentication = lib.mkDefault false;
      KbdInteractiveAuthentication = lib.mkDefault false;
      PermitRootLogin = lib.mkDefault "no";
    };
  };

  # Configure network proxy if necessary
  # networking.proxy.default = "http://user:password@proxy:port/";
  # networking.proxy.noProxy = "127.0.0.1,localhost,internal.domain";

  # Open ports in the firewall explicitly per host when needed (e.g., VNC 5900 / RDP 3389).
  # networking.firewall.allowedTCPPorts = [ ... ];
  # networking.firewall.allowedUDPPorts = [ ... ];
}

