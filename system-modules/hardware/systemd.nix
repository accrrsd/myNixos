{ ... }:

{
  services.journald.settings.Journal = {
    SystemMaxUse = "50M";
    SystemMaxFiles = 5;
    RateLimitIntervalSec = "30s";
    RateLimitBurst = 500;
  };
}