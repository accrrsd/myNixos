{ ... }:

{
  services.sing-box = {
    enable = true;
    settings = {
      log = {
        level = "warn";
        timestamp = true;
      };

      dns = {
        servers = [
          {
            tag = "magicdns";
            type = "https";
            server = "217.144.190.216";
            server_port = 443;
            path = "/dns-query";
            tls.server_name = "dns.magicdns.ru";
          }
        ];
      };

      inbounds = [
        {
          type = "http";
          tag = "http-in";
          listen = "127.0.0.1";
          listen_port = 20171;
        }
      ];

      outbounds = [
        {
          type = "direct";
          tag = "direct";
        }
      ];
    };
  };
}