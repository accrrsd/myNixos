{ pkgs, ... }:
{
  # Install river 0.5.x as a bare compositor engine (no display-manager session;
  # register a session later once your custom WM client is ready).
  environment.systemPackages = with pkgs; [
    river
    wlr-randr
    foot
    grim
    slurp
    wl-clipboard
  ];
}
