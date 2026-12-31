{ pkgs, lib, ... }:

# Two "summarize" tools, both usable from the shell:
#
# - `summarize`  (steipete/summarize, npm @steipete/summarize):
#     Link/file -> clean text -> LLM summary. STT chain: Groq cloud -> local
#     whisper.cpp -> cloud. Local whisper.cpp is wired here via
#     SUMMARIZE_WHISPER_CPP_BINARY / SUMMARIZE_WHISPER_CPP_MODEL_PATH.
#     The npm tarball ships a prebuilt dist/ but NO lockfile and no bundled
#     deps, so node_modules are installed from the vendored
#     ./package-lock.json (regenerate with `npm install --package-lock-only`
#     after a version bump).
#
# - `summarizer` (martinopiaggi/summarize, PyPI martino-summarize):
#     Local-first multi-source video summarizer. Tries YouTube subtitles
#     first, ASR only for caption-less/local media. Its optional `whisper`
#     extra pulls openai-whisper (~2GB PyTorch) and has no whisper.cpp
#     support, so it is intentionally NOT packaged here; for local STT use
#     `summarize` above, or martin's own Groq cloud whisper.
#
# Both tools need an LLM API key at runtime (e.g. GOOGLE_API_KEY/GROQ_API_KEY).
let
  # whisper.cpp STT for steipete/summarize. nixpkgs builds whisper-cpp
  # CPU-only (no CUDA), fine for large-v3-turbo-q5_0 on this machine.
  whisperModel = pkgs.fetchurl {
    url = "https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-large-v3-turbo-q5_0.bin";
    hash = "sha256-OUIhcJzVrR9AxG5gMcphvOiJMebgiMGIKUxtWlX/p+I=";
  };

  steipeteSummarize = pkgs.buildNpmPackage rec {
    pname = "steipete-summarize";
    version = "0.31.2";

    src = pkgs.fetchurl {
      url = "https://registry.npmjs.org/@steipete/summarize/-/summarize-${version}.tgz";
      hash = "sha512-FcljzBvMwqG3zGGEvuaZHDHYuNIPSNzVcf4JRfWPmAE9IQWoOSLCOO5HwdSYBcHBz2oGYnLObfdv2MMbRgbZoQ==";
    };

    # dist/ is prebuilt inside the tarball; the upstream build script needs
    # the pnpm monorepo and is not shipped.
    dontNpmBuild = true;

    # npm ci only needs the lockfile present in the source tree (deps come
    # from the offline cache below).
    postPatch = "cp ${./package-lock.json} package-lock.json";

    # The tarball has no lockfile, so the default src-based fetchNpmDeps
    # cannot be used; feed the vendored lockfile to prefetch-npm-deps instead.
    npmDeps = pkgs.fetchNpmDeps {
      name = "${pname}-${version}-npm-deps";
      src = pkgs.runCommand "${pname}-lock-src" { } ''
        mkdir -p $out
        cp ${./package-lock.json} $out/package-lock.json
      '';
      hash = "sha256-zdsqtY28m9GL3wB2BBjJu5HpUCL9pNTfzdcp+MKhocw=";
    };

    # Production deps only; node_modules is then already pruned, so skip the
    # (network-prone) `npm prune` step of the install hook.
    npmInstallFlags = [ "--omit=dev" ];
    dontNpmPrune = true;

    # steipete ships both `summarize` and `summarizer` bins (same dist/cli.js).
    # `summarizer` belongs to martinopiaggi/summarize below, so drop the alias.
    postInstall = "rm -f $out/bin/summarizer";

    meta = with lib; {
      description = "Link/file to clean text to LLM summary (steipete/summarize)";
      homepage = "https://github.com/steipete/summarize";
      license = licenses.mit;
      mainProgram = "summarize";
    };
  };

  martinSummarize = pkgs.python3Packages.buildPythonPackage rec {
    pname = "martino-summarize";
    version = "0.8.0";
    pyproject = true;

    src = pkgs.fetchurl {
      url = "mirror://pypi/m/martino-summarize/martino_summarize-${version}.tar.gz";
      hash = "sha256-dEnNyOLFu1p5Lwvf0Hgw3wsYL1Xv8Egwl6ak7ZgW1pg=";
    };

    build-system = [ pkgs.python3Packages.setuptools ];

    dependencies = with pkgs.python3Packages; [
      python-dotenv
      youtube-transcript-api
      pytubefix
      groq
      yt-dlp
      aiohttp
      requests
      pyyaml
    ];

    doCheck = false;
    pythonImportsCheck = [ "summarizer" ];

    meta = with lib; {
      description = "Local-first multi-source video summarizer (martinopiaggi/summarize)";
      homepage = "https://github.com/martinopiaggi/summarize";
      license = licenses.mit;
      mainProgram = "summarizer";
    };
  };

  # steipete/summarize wrapper: point it at the local whisper.cpp + model and
  # make sure ffmpeg (it shells out for audio extraction) is on PATH.
  # (symlinkJoin + postFixup wrapProgram does not fire here, so use an
  # explicit wrapper script like the agy module does.)
  summarize = pkgs.writeShellScriptBin "summarize" ''
    export SUMMARIZE_WHISPER_CPP_BINARY="${pkgs.whisper-cpp}/bin/whisper-cli"
    export SUMMARIZE_WHISPER_CPP_MODEL_PATH="${whisperModel}"
    export PATH="${lib.makeBinPath [ pkgs.ffmpeg ]}:$PATH"
    exec "${steipeteSummarize}/bin/summarize" "$@"
  '';

  # martin/summarize wrapper: ffmpeg is required at runtime (audio extraction).
  summarizer = pkgs.writeShellScriptBin "summarizer" ''
    export PATH="${lib.makeBinPath [ pkgs.ffmpeg pkgs.yt-dlp ]}:$PATH"
    exec "${martinSummarize}/bin/summarizer" "$@"
  '';
in
{
  config = {
    home.packages = [
      summarize
      summarizer
      # direct whisper-cli access (models via whisper-cpp-download-ggml-model)
      pkgs.whisper-cpp
    ];
  };
}