{ ... }:

# OpenCode configuration, managed declaratively via HM. Only LEAF paths are
# linked into ~/.config/opencode/, so everything else there (plugins/,
# node_modules/, cli.json, tui.json, service.json, user-added skills/agents)
# stays untouched and coexists with these managed entries.
{
  config = {
    xdg.configFile."opencode/opencode.jsonc".source = ./opencode.jsonc;
    xdg.configFile."opencode/agents/bagy.md".source = ./agents/bagy.md;
    xdg.configFile."opencode/agents/dagy.md".source = ./agents/dagy.md;
    xdg.configFile."opencode/skills/bagy-delegation".source = ./skills/bagy-delegation;
  };
}
