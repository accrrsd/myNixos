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
    listExclude = [
      "us.aws.cdn.hf.co"
      "cas-bridge.xethub.hf.co"
      "api.huggingface.co"
      "cdn-lfs.huggingface.co"
      "cdn-lfs.hf.co"
      "models.huggingface.co"
      "datasets.huggingface.co"
      "spaces.huggingface.co"
      "hf.co"
      "*.hf.co"
      "*.huggingface.co"
      "*.hf.space"
      "*.spaces.huggingface.co"
      "xethub.hf.co"
      "*.xethub.hf.co"
      "cas-bridge.xethub.hf.co"
      "gradio-builds.hf.co"
      "staging.huggingface.co"
      "moon-ci.huggingface.co"
      "moon.huggingface.co"
      "discuss.huggingface.co"
      "hf-mirror.com"
    ];

    ipsetAll = [ ];
    ipsetExclude = [ ];

    nfqwsAppend = [
      ''--filter-udp=50000-65000 --dpi-desync=fake --dpi-desync-repeats=6''
    ];
  };
}

# can test stategies with sudo zapret-test-strategies