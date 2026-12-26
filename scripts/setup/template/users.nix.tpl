{ pkgs, inputs, ... }: {
  programs.zsh.enable = true;

  users.users.{{USER_NAME}} = {
    isNormalUser = true;
    description = "{{USER_NAME}}";
    extraGroups = [ "networkmanager" "wheel" "nixos-editors" ];
    shell = pkgs.zsh;
  };

  home-manager = {
    useGlobalPkgs = true;
    useUserPackages = true;
    extraSpecialArgs = { inherit inputs; };
    users = {
      {{USER_NAME}} = import ./{{USER_NAME}};
    };
  };
}
