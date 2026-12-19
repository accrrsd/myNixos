{ config, ... }:
{
  programs.zsh = {
    enable = true;
    dotDir = "${config.xdg.configHome}/zsh";
  
    history = {
      size = 10000;
      save = 10000;
      share = true;
      ignoreDups = true;
      ignoreSpace = true;
    };
    # allows use xdg.configFile to autocomplete zsh scripts
    initContent = ''  
      mkdir -p $HOME/.config/zsh/completions
      fpath=($HOME/.config/zsh/completions $fpath)
    '';
  };
}