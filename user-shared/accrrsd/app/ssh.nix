{ ... }:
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

  # Active key: ~/.ssh/id_rsa (already registered with GitHub as `accrrsd`).
  # Helper to provision a fresh key if ever needed:
  #   /nixos-config/scripts/setup/create-ssh-github.sh [email]
}
