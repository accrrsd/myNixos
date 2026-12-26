{ ... }:

{
  services.journald.settings.Journal = {
    SystemMaxUse = "500M";
    SystemMaxFileSize = "50M";
    SystemMaxFiles = 10;
    RateLimitIntervalSec = "30s";
    RateLimitBurst = 500;
  };
}