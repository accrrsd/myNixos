# DESC: Discord with vencord and declarative config.
# REQUIRES: Flake nixcord.url = "github:4evy/nixcord";
# NOTE: config etc can be found here: https://github.com/4evy/nixcord
{ inputs, lib, ... }: {
  imports = [ inputs.nixcord.homeModules.nixcord ];
  programs.nixcord.enable = true;
  programs.nixcord.discord.electron = {
    enable = true;
    clientMod = "vencord";
  };
  # try to use theme
  programs.nixcord.config.enabledThemes = lib.mkDefault ["midnight-discord.css"];
}