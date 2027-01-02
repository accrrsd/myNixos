{ pkgs, ... }:

# Pi (pi.dev) coding agent configuration, managed declaratively via Home Manager.
# Only ~/.pi/agent/settings.json is linked here so auth, sessions, and caches
# in ~/.pi/agent/ remain mutable and untouched.
#
# Note: because settings.json is symlinked to the read-only /nix/store,
# imperative commands that edit it (`pi install`, `pi remove`, or installing
# via `/plugins` in pi-plugin-manager) will not be able to rewrite this file.
# Manage the starter list in ./settings.json and run `nrebuild` / `hswitch`.
#
# Every command in ./mcp.json must be an executable on PATH (e.g. provided via
# home.packages below or by another system service).
{
  config = {
    home.packages = [
      pkgs.unstable.pi-coding-agent
    ];

    home.sessionVariables = {
      PI_SKIP_VERSION_CHECK = "1";
    };

    home.file.".pi/agent/settings.json".source = ./settings.json;
    home.file.".pi/agent/models.json".source = ./models.json;
    home.file.".pi/agent/mcp.json".source = ./mcp.json;
    home.file.".pi/agent/skills/web-research".source = ../opencode/skills/web-research;
  };
}
