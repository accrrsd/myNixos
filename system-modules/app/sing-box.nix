# Local DNS-aware proxy for AI traffic (primarily OpenCode).
#
# Architecture:
#   - HTTP inbound on 127.0.0.1:20171 (loopback only, no firewall exposure).
#   - Split DNS:
#       * Google/Antigravity domains -> MagicDNS DoH (dns.magicdns.ru, IP-pinned,
#         same settings as the docker agy stack: /mnt/hdd1/0_Armamentarium/1_docker_agy).
#         MagicDNS resolves them to its own edge (217.144.190.216 / 109.120.187.249)
#         which serves valid *.google.com certificates, so TLS verifies correctly.
#       * Everything else -> plain Cloudflare (1.1.1.1).
#   - Two `direct` outbounds that differ only in their resolver; route rules
#     pick one by domain. NOTE: sing-box >= 1.12 ignores dns.rules for outbound
#     (proxy) resolution, so per-outbound `domain_resolver` + route rules is the
#     correct mechanism (verified against sing-box 1.14.7).
#
# Effect: any process pointed at this proxy gets uncensored Google/Antigravity
# resolution, while all other traffic passes through untouched. That is how
# OpenCode gets "only certain models proxied" without per-model proxy support:
# the antigravity plugin only talks to google domains; local providers stay on
# loopback (OpenCode excludes loopback from proxying automatically).
#
# Wiring OpenCode: `opencode-proxy on` (scripts/QoL/opencode-proxy.sh) persists
# the proxy env vars in OpenCode's private service config — a one-time setup
# that survives reboots. Under the hood it runs:
#   opencode service set env HTTPS_PROXY http://127.0.0.1:20171
#   opencode service set env HTTP_PROXY  http://127.0.0.1:20171
#   opencode service set env NO_PROXY localhost,127.0.0.1,::1,192.168.0.0/16,10.0.0.0/8,172.16.0.0/12,.local
#   opencode service start
# Undo with `opencode-proxy off` (or `opencode service unset env <NAME>` + restart).
{ ... }:

{
  services.sing-box = {
    enable = true;
    settings = {
      log = {
        level = "warn";
        timestamp = true;
      };

      dns = {
        servers = [
          {
            tag = "magicdns";
            type = "https";
            # Pinned IP (from the docker agy config.json) so no bootstrap lookup
            # is needed; SNI is still sent as dns.magicdns.ru via tls.server_name.
            server = "217.144.190.216";
            server_port = 443;
            path = "/dns-query";
            tls.server_name = "dns.magicdns.ru";
          }
          {
            tag = "cloudflare";
            type = "udp";
            server = "1.1.1.1";
            # Alternative for non-Google resolution (sing-box 1.14 rejects
            # duplicate server tags, so pick exactly one):
            # { tag = "google-dns"; type = "udp"; server = "8.8.8.8"; }
          }
        ];
      };

      inbounds = [
        {
          type = "http";
          tag = "http-in";
          listen = "127.0.0.1";
          # Same port the legacy orca wrapper (user-modules/0_legacy/orca.nix) expected.
          listen_port = 20171;
        }
      ];

      outbounds = [
        {
          type = "direct";
          tag = "direct-google";
          domain_resolver = "magicdns";
        }
        {
          type = "direct";
          tag = "direct";
          domain_resolver = "cloudflare";
        }
      ];

      route = {
        rules = [
          {
            # Domains that must resolve through MagicDNS (its edge serves valid
            # Google certificates). Extend this list to route more domains.
            domain_suffix = [
              "google" # antigravity.google
              "google.com" # accounts.google.com
              "googleapis.com" # cloudcode-pa / daily-cloudcode-pa / oauth2 / generativelanguage
              "google.dev" # ai.google.dev
              "gstatic.com"
              "googleusercontent.com"
              "ggpht.com"
            ];
            outbound = "direct-google";
          }
        ];
        final = "direct";
      };
    };
  };
}