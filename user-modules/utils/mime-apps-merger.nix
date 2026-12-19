# this module allow user use nix config AND rewrite it via apps or hands. Read option description.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.user-modules.mimeApps;

  # Pre-rendered mimeapps.list used to seed the user-owned file in
  # "prefer user" mode (same generator Home Manager itself uses).
  seedFile = (pkgs.formats.ini { }).generate "mimeapps.list" {
    "Default Applications" = cfg.associations;
  };
in
{
  options.user-modules.mimeApps = {
    prefer = lib.mkOption {
      type = lib.types.enum [
        "user"
        "nix"
      ];
      default = "user";
      description = ''
        Who owns ~/.config/mimeapps.list:

        - "user": the file is seeded once from `associations` and then owned
          by the user. Home Manager stops managing it, so runtime changes
          (file-manager "open with", xdg-mime, etc.) survive switches.
          Delete the file and rebuild to re-seed.
        - "nix": Home Manager manages the file as a read-only store symlink.
          `associations` is the source of truth and is re-applied on every
          switch; runtime edits are overwritten.
      '';
    };

    associations = lib.mkOption {
      type = lib.types.attrsOf lib.types.str;
      default = { };
      description = ''
        MIME type -> .desktop file name, e.g. { "text/html" = "firefox.desktop"; }.
        Consumed by both modes: "user" seeds these into ~/.config/mimeapps.list
        once, "nix" applies them via xdg.mimeApps.defaultApplications.
      '';
    };
  };

  config = lib.mkMerge [
    (lib.mkIf (cfg.prefer == "nix") {
      xdg.mimeApps.enable = lib.mkForce true;
      xdg.mimeApps.defaultApplications = cfg.associations;
    })

    (lib.mkIf (cfg.prefer == "user") {
      # Take the file away from Home Manager so it becomes a regular, writable
      # file. settings.nix enables xdg.mimeApps, hence mkForce.
      xdg.mimeApps.enable = lib.mkForce false;

      # Seed once after Home Manager finished managing files: linkGeneration
      # removes the previously managed store symlink, then we create a real
      # file only if none exists. Existing user files are never touched.
      home.activation.seedMimeApps = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
        mime_file="${config.home.homeDirectory}/.config/mimeapps.list"
        if [ ! -e "$mime_file" ]; then
          install -Dm644 ${seedFile} "$mime_file"
        fi
      '';
    })
  ];
}
