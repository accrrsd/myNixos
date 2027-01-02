{ config, lib, ... }:
{
  services.ssh-agent.enable = true;

  programs.ssh = {
    enable = true;
    enableDefaultConfig = false;
    settings = {
      "*" = {
        AddKeysToAgent = "yes";
        IdentityFile = "~/.ssh/id_rsa";
      };
      "github.com" = {
        IdentitiesOnly = "yes";
      };
    };
  };

  # OpenSSH rejects ~/.ssh/config when it is a symlink into /nix/store (root-owned).
  # Copy the generated file to a real 0600 file owned by the user on activation.
  home.activation.fixSshConfigPermissions = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
    if [ -L "$HOME/.ssh/config" ]; then
      target=$(readlink -f "$HOME/.ssh/config")
      rm -f "$HOME/.ssh/config"
      install -m 600 "$target" "$HOME/.ssh/config"
    fi
    chmod 700 "$HOME/.ssh"
  '';

  # Active key: ~/.ssh/id_rsa (already registered with GitHub as `accrrsd`).
  # Helper to provision a fresh key if ever needed:
  #   /nixos-config/scripts/setup/create-ssh-github.sh [email]
}
