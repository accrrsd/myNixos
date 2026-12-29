{ pkgs, ... }:

# OpenCode configuration, managed declaratively via HM. Only LEAF paths are
# linked into ~/.config/opencode/, so everything else there (plugins/,
# node_modules/, cli.json, tui.json, service.json, user-added skills/agents)
# stays untouched and coexists with these managed entries.
#
# Local research stack (paired with system-modules/app/searxng.nix):
# - `mcp-searxng`: nixpkgs wrapper talking to http://127.0.0.1:8888.
# - `crawl4ai-mcp`: local FastMCP stdio wrapper around Crawl4AI + Nix-packaged
#   Playwright Chromium. Kept in its own python env (NOT placed in
#   home.packages directly) so it does not collide with the single bin/python3
#   owned by user-modules/utils/code-libs.nix.
let
  # nixpkgs 26.11 still lists broken `patchright` and conflicting
  # `unclecode-litellm` (collides with `litellm` in buildEnv) inside
  # crawl4ai.dependencies. Dropping both and disabling checks keeps the build
  # clean and avoids pulling torch/triton/transformers test-only dependencies.
  crawl4ai-pkg = pkgs.python3Packages.crawl4ai.overridePythonAttrs (old: {
    pythonRemoveDeps = (old.pythonRemoveDeps or [ ]) ++ [ "unclecode-litellm" ];
    dependencies = builtins.filter (
      d:
      !builtins.elem (d.pname or "") [
        "patchright"
        "unclecode-litellm"
      ]
    ) old.dependencies;
    doCheck = false;
    nativeCheckInputs = [ ];
  });

  crawl4ai-py = pkgs.python3.withPackages (ps: [
    crawl4ai-pkg
    ps.mcp
  ]);

  crawl4ai-mcp = pkgs.writeShellScriptBin "crawl4ai-mcp" ''
    export PLAYWRIGHT_BROWSERS_PATH="${pkgs.playwright-driver.browsers}"
    export PLAYWRIGHT_SKIP_VALIDATE_HOST_REQUIREMENTS="true"
    exec "${crawl4ai-py}/bin/python3" "${./crawl4ai-mcp/server.py}" "$@"
  '';
in
{
  config = {
    home.packages = [
      pkgs.mcp-searxng
      crawl4ai-mcp
    ];

    xdg.configFile."opencode/opencode.jsonc".source = ./opencode.jsonc;
    xdg.configFile."opencode/agents/bagy.md".source = ./agents/bagy.md;
    xdg.configFile."opencode/agents/dagy.md".source = ./agents/dagy.md;
    xdg.configFile."opencode/agents/research.md".source = ./agents/research.md;
    xdg.configFile."opencode/skills/bagy-delegation".source = ./skills/bagy-delegation;
    xdg.configFile."opencode/skills/web-research".source = ./skills/web-research;
  };
}
