{ pkgs, ... }:

let
  defaultWallpaperDir = ../../../src/predefined-wallpaper;

  selectWallpaperScript = pkgs.replaceVarsWith {
    name = "select-wallpaper";
    src = ./select-wallpaper.sh;
    replacements = { inherit defaultWallpaperDir; };
    dir = "bin";
    isExecutable = true;
  };
  
  selectWallpaper = pkgs.symlinkJoin {
    name = "select-wallpaper-with-completion";
    paths = [ selectWallpaperScript ];

    postBuild = ''
      # bash
      mkdir -p $out/share/bash-completion/completions
      cat << 'EOF' > $out/share/bash-completion/completions/select-wallpaper
      _select_wallpaper_completion() {
          local cur
          COMPREPLY=()
          cur="${"$"}{COMP_WORDS[COMP_CWORD]}"
          
          local schemes="tonal-spot fidelity content expressive fruit-salad rainbow neutral monochrome"
          local modes="light dark"
          local opts="--awww-only --WE-only --show-list --help"

          if [[ "${"$"}{cur}" == -* ]] ; then
              COMPREPLY=( $(compgen -W "${"$"}{opts}" -- "${"$"}{cur}") )
              return 0
          fi

          if [[ ${"$"}{COMP_CWORD} -eq 1 ]] ; then
              COMPREPLY=( $(compgen -W "${"$"}{schemes} ${"$"}{opts}" -- "${"$"}{cur}") )
              return 0
          fi

          if [[ ${"$"}{COMP_CWORD} -eq 2 ]] ; then
              COMPREPLY=( $(compgen -W "${"$"}{modes}" -- "${"$"}{cur}") )
              return 0
          fi
      }
      complete -F _select_wallpaper_completion select-wallpaper
      EOF

      # zsh
      mkdir -p $out/share/zsh/site-functions
      cat << 'EOF' > $out/share/zsh/site-functions/_select-wallpaper
      #compdef select-wallpaper

      local -a schemes modes
      schemes=(
          'tonal-spot:Default Material You palette'
          'fidelity:Matches the source color closely'
          'content:Optimized for content-based colors'
          'expressive:High contrast and bold colors'
          'fruit-salad:High saturation playful mix'
          'rainbow:Vivid colors'
          'neutral:Desaturated minimalist palette'
          'monochrome:Shades of a single color'
      )
      modes=('light:Light theme mode' 'dark:Dark theme mode')

      case $CURRENT in
          2)
              _describe 'schemes' schemes
              ;;
          3)
              _describe 'modes' modes
              ;;
      esac
      EOF
    '';
  };

  clipboardPicker = pkgs.writeShellScriptBin "clipboard-picker" (builtins.readFile ./clipboard-picker.sh);
  emojiList = pkgs.writeText "emoji-list.txt" (builtins.readFile ../../../src/emoji-list.txt);
  # bake the emoji list store path into the script (@emojiList@) so the
  # rofi fallback finds it regardless of how the script is invoked
  emojiPicker = pkgs.replaceVarsWith {
    name = "emoji-picker";
    src = ./emoji-picker.sh;
    replacements = { inherit emojiList; };
    dir = "bin";
    isExecutable = true;
  };

  selectWallpaperTui = pkgs.writeShellApplication {
    name = "select-wallpaper-tui";
    runtimeInputs = with pkgs; [ fzf procps chafa ];
    text = builtins.readFile ./select-wallpaper-tui.sh;
  };
in
[ selectWallpaper selectWallpaperTui clipboardPicker emojiPicker ]