{ config, lib, pkgs, ... }:

let
  cfg = config.system-modules.liquidctl;
in
{
  options.system-modules.liquidctl = {
    enable = lib.mkEnableOption "Water Pump Controller";

    pumpSpeed = lib.mkOption {
      type = lib.types.ints.between 10 100;
      default = 60;
      description = "Water Pump Speed Percent (10-100)";
    };
  };

  config = lib.mkIf cfg.enable {
    environment.systemPackages = with pkgs; [ liquidctl ];

    systemd.services.liquidctl = {
      description = "Initialize liquidctl and set pump speed to ${toString cfg.pumpSpeed}%";
      wantedBy = [ "multi-user.target" ];
      after = [ "multi-user.target" ];
      serviceConfig = {
        Type = "oneshot";
        ExecStart = [
          "${pkgs.liquidctl}/bin/liquidctl initialize all"
          "${pkgs.liquidctl}/bin/liquidctl set pump speed ${toString cfg.pumpSpeed}"
        ];
        RemainAfterExit = true;
      };
    };
  };
}