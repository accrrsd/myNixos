{
  pkgs,
  config,
  ...
}:

let
  # Wrapper that runs Orca through the local sing-box proxy
  # (see system-modules/app/sing-box.nix, HTTP inbound on 127.0.0.1:20171
  # with MagicDNS DoH resolution). Only this process tree gets the proxy
  # env vars, so the rest of the PC keeps using the system DNS.
  # Electron and child processes (e.g. the `agy` agent CLI) inherit them.
  #
  # NOTE: the AppImage must be executable, otherwise exec fails with
  # "Permission denied". If you re-download it, run:
  #   chmod +x ~/AppImages/orca-linux.AppImage
  # or switch to a declarative fetchurl + appimage-run setup.
  #
  # NOTE: Orca keeps a persistent daemon and `orca-terminal-host` alive
  # across restarts, and new terminal tabs are spawned by the terminal
  # host, not by the GUI process. So after changing this wrapper you must
  # kill everything and start again, otherwise terminals keep the old env:
  #   pkill -f orca-ide
  #   pkill -f daemon-entry.js
  #   pkill -f orca-terminal-host
  #   orca
  #
  # Verify it works (in a terminal inside Orca):
  #   echo $HTTPS_PROXY                 # expect http://127.0.0.1:20171
  #   curl -vI https://antigravity.google
  # Look for "Uses proxy env variable https_proxy", "Trying 127.0.0.1:20171"
  # and "CONNECT ... 200 Connection established" in the curl output.
  orca = pkgs.writeShellScriptBin "orca" ''
    export http_proxy="http://127.0.0.1:20171"
    export https_proxy="$http_proxy"
    export HTTP_PROXY="$http_proxy"
    export HTTPS_PROXY="$https_proxy"
    export no_proxy="localhost,127.0.0.1,::1,192.168.0.0/16,10.0.0.0/8,172.16.0.0/12,.local"
    export NO_PROXY="$no_proxy"
    exec ${config.home.homeDirectory}/AppImages/orca-linux.AppImage "$@"
  '';
in
{
  home.packages = [ orca ];
}