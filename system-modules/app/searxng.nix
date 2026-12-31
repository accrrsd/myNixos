# Local SearXNG meta-search server for OpenCode research (loopback only).
#
# - Listens on http://127.0.0.1:8888 (not exposed in the firewall).
# - Enables JSON API (`search.formats = [ "html" "json" ]`) so `mcp-searxng`
#   and local scripts can query /search?format=json.
# - `searx-secret` generates /var/lib/searx/secret.env once on first boot so
#   no secret ends up in the world-readable Nix store and `nrebuild` works
#   without manual setup.
# - Rate limiter is disabled because this instance is strictly loopback-only
#   and AI research agents intentionally issue bursts of queries.
#
# If an upstream engine needs split DNS via the local sing-box proxy
# (system-modules/app/sing-box.nix), configure `outgoing.proxies` here to
# point at `http://127.0.0.1:20171`.
{ pkgs, ... }:

{
  services.searx = {
    enable = true;
    package = pkgs.searxng;
    # Valkey/Redis is only needed when `server.limiter` is enabled.
    redisCreateLocally = false;
    environmentFile = "/var/lib/searx/secret.env";

    settings = {
      use_default_settings = true;

      server = {
        bind_address = "127.0.0.1";
        port = 8888;
        secret_key = "$SEARX_SECRET_KEY";
        limiter = false;
        image_proxy = false;
      };

      search = {
        safe_search = 0;
        autocomplete = "duckduckgo";
        formats = [
          "html"
          "json"
        ];
      };

      outgoing = {
        request_timeout = 10.0;
        max_request_timeout = 15.0;
      };

      # Tune default engines for this host's IP:
      # - Enable `bing` (returns results reliably without CAPTCHA/429).
      # - Disable `google cse` and `wikidata` (consistently returning 429/403).
      # `brave` and `duckduckgo` are kept enabled so they can recover once
      # excluded from zapret (`system-modules/app/zapret-discord-youtube.nix`).
      engines = [
        {
          name = "bing";
          disabled = false;
        }
        {
          name = "google cse";
          disabled = true;
        }
        {
          name = "wikidata";
          disabled = true;
        }
      ];
    };
  };

  systemd.services.searx-secret = {
    description = "Generate SearXNG secret key if missing";
    before = [
      "searx-init.service"
      "searx.service"
    ];
    requiredBy = [
      "searx-init.service"
      "searx.service"
    ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      StateDirectory = "searx";
      StateDirectoryMode = "0700";
      User = "searx";
      Group = "searx";
    };
    script = ''
      if [ ! -s /var/lib/searx/secret.env ]; then
        umask 077
        printf 'SEARX_SECRET_KEY=%s\n' "$(${pkgs.openssl}/bin/openssl rand -hex 32)" > /var/lib/searx/secret.env
      fi
    '';
  };
}
