### REQUIRES ZAPRET-DISCORD-YOUTUBE in FLAKES, https://github.com/kartavkun/zapret-discord-youtube
{ inputs, ... }:

{
  imports = [
    inputs.zapret-discord-youtube.nixosModules.withTestTools
  ];

  services.zapret-discord-youtube = {
    enable = true;
    configName = "general(ALT11)";

    gameFilter = "null";

    # Populate these with real domains/IPs as needed (placeholders removed).
    listGeneral = [ ];
    # zapret's --hostlist-exclude matches exact domain and all its subdomains
    # automatically; glob wildcards (`*.`) are NOT supported.
    listExclude = [
      "huggingface.co"
      "hf.co"
      "hf.space"
      "hf-mirror.com"
      "search.brave.com"
      "duckduckgo.com"
    ];

    ipsetAll = [ ];
    ipsetExclude = [ ];

    nfqwsAppend = [
      ''--filter-udp=50000-65000 --dpi-desync=fake --dpi-desync-repeats=6''
    ];
  };
}

# can test stategies with sudo zapret-test-strategies