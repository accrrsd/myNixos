#!/usr/bin/env bash
# opencode-proxy — toggle the local sing-box proxy for the OpenCode background service.
#
# The env vars set here are persisted in OpenCode's private service config,
# so `on` only needs to be run ONCE — they survive reboots. sing-box itself
# starts at boot via systemd (system-modules/app/sing-box.nix).
#
# Usage:
#   opencode-proxy on       point the service at http://127.0.0.1:20171 and start it
#   opencode-proxy off      remove the persisted env vars (service picks it up on next start)
#   opencode-proxy status   show persisted env vars and sing-box state

set -euo pipefail

PROXY_URL="http://127.0.0.1:20171"
NO_PROXY_VALUE="localhost,127.0.0.1,::1,192.168.0.0/16,10.0.0.0/8,172.16.0.0/12,.local"

die() {
    echo "error: $*" >&2
    exit 1
}

# bash /dev/tcp probe: is something actually accepting connections?
proxy_listening() {
    timeout 1 bash -c "</dev/tcp/127.0.0.1/20171" 2>/dev/null
}

command -v opencode >/dev/null 2>&1 || die "opencode not found in PATH"

case "${1:-}" in
    on)
        if ! proxy_listening; then
            echo "warning: nothing listening on 127.0.0.1:20171 - is sing-box running? (systemctl status sing-box)" >&2
        fi
        opencode service set env HTTPS_PROXY "$PROXY_URL"
        opencode service set env HTTP_PROXY "$PROXY_URL"
        opencode service set env NO_PROXY "$NO_PROXY_VALUE"
        # set env stops a running service; start it again with the new env
        opencode service start
        echo "done: OpenCode service uses $PROXY_URL (persisted across reboots)"
        ;;
    off)
        opencode service unset env HTTPS_PROXY
        opencode service unset env HTTP_PROXY
        opencode service unset env NO_PROXY
        # unset also stops a running service; it will be (re)started proxy-free
        # on the next `opencode` invocation, so no explicit start here
        echo "done: proxy env removed from the OpenCode service"
        ;;
    status)
        echo "== persisted service env =="
        opencode service get env
        echo
        echo "== sing-box =="
        systemctl is-active sing-box 2>/dev/null || echo "sing-box: not active"
        if proxy_listening; then
            echo "proxy listener: 127.0.0.1:20171 OK"
        else
            echo "proxy listener: 127.0.0.1:20171 DOWN"
        fi
        ;;
    *)
        echo "usage: opencode-proxy {on|off|status}"
        exit 1
        ;;
esac