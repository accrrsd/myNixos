# Legacy standalone module: provides the ags-yt-play script used by the
# MusicPlayer widget (now in legacy/ags-music-player/MusicPlayer/).
# Not imported by the active config — see README.md in this directory.
{ pkgs, ... }:
let
  # Downloads YouTube audio over HTTP/3 (QUIC) and plays it with mpv.
  # Direct TCP/TLS to googlevideo.com is blocked on this network, but QUIC
  # (the transport browsers use) works: yt-dlp resolves metadata + the signed
  # stream URL, curl --http3-only fetches the audio into a cache dir, and mpv
  # plays the local file. mpv + mpris.so then expose full MPRIS metadata
  # (title/duration/seek) to the MusicPlayer widget.
  ags-yt-play = pkgs.writeShellApplication {
    name = "ags-yt-play";
    runtimeInputs = [ pkgs.python3 pkgs.curl pkgs.procps ];
    text = ''
      set -euo pipefail
      url="$1"
      self_pid=$$
      for pid in $(pgrep -f "ags-yt-play" 2>/dev/null || true); do
        if [ "$pid" != "$self_pid" ]; then
          kill -TERM -- "-$pid" 2>/dev/null || kill -TERM "$pid" 2>/dev/null || true
        fi
      done
      # reap orphaned players still reading from the cache dir
      for pid in $(pgrep -f "\.cache/ags-yt/" 2>/dev/null || true); do
        if [ "$pid" != "$self_pid" ]; then
          kill -TERM "$pid" 2>/dev/null || true
        fi
      done
      meta="$(yt-dlp -J --no-playlist "$url")"
      id="$(printf '%s' "$meta" | python3 -c 'import json,sys; print(json.load(sys.stdin)["id"])')"
      title="$(printf '%s' "$meta" | python3 -c 'import json,sys; print(json.load(sys.stdin).get("title") or "Unknown")')"
      stream="$(yt-dlp -f bestaudio -g --no-playlist "$url" | head -1)"
      cache_dir="$HOME/.cache/ags-yt"
      mkdir -p "$cache_dir"
      out="$cache_dir/$id.webm"
      if [ ! -s "$out" ]; then
        tmp="$out.part.$$"
        loading_file="$cache_dir/.loading"
        printf '%s' "$title" > "$loading_file"
        trap 'rm -f "$loading_file"' EXIT
        curl --http3-only -fsL -o "$tmp" "$stream" || curl -fsL --connect-timeout 15 -o "$tmp" "$stream"
        mv "$tmp" "$out"
        rm -f "$loading_file"
        trap - EXIT
      fi
      exec mpv --no-video --really-quiet --force-media-title="$title" "$out"
    '';
  };
in
{
  home.packages = [ ags-yt-play ];
}
