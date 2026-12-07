{ delib, ... }: {
  denix.modules."networking.dnscrypt" = { cfg, ... }: {
    options = with delib; {
      enable = boolOption true;
      address = strOption "127.0.0.1";
      port = portOption 42853;
      serverNames = listOfOption str [ ];
      relays = listOfOption str [ "*" ];
      bootstrapResolvers = listOfOption str [
        "9.9.9.11"
        "2620:fe::fe"
      ];
      cloakingRules = attrsOfOption (listOf str) [ ];
    };

    myconfig.ifEnabled.persist.directories = [
      {
        directory = "/var/lib/dnscrypt-proxy";
        user = "dnscrypt-proxy";
        group = "dnscrypt-proxy";
        mode = "0700";
      }
    ];

    nixos.ifEnabled =
      {
        lib,
        config,
        pkgs,
        ...
      }:
      let
        portStr = toString cfg.port;
        v4Bootstrap = builtins.filter (ip: !(lib.hasInfix ":" ip)) cfg.bootstrapResolvers;
        v6Bootstrap = builtins.filter (ip: lib.hasInfix ":" ip) cfg.bootstrapResolvers;
      in
      {
        ids.uids.dnscrypt-proxy = 384;
        ids.gids.dnscrypt-proxy = 384;

        users.users.dnscrypt-proxy = {
          isSystemUser = true;
          uid = config.ids.uids.dnscrypt-proxy;
          group = "dnscrypt-proxy";
          home = "/var/lib/dnscrypt-proxy";
        };
        users.groups.dnscrypt-proxy = {
          gid = config.ids.gids.dnscrypt-proxy;
        };

        services.dnscrypt-proxy = {
          enable = true;
          settings = {
            listen_addresses = [
              "${cfg.address}:${portStr}"
              "[::1]:${portStr}"
            ];

            require_dnssec = true;
            require_nolog = true;
            require_nofilter = true;

            dnscrypt_servers = true;
            doh_servers = false;
            odoh_servers = false;
            pqdnscrypt = true;
            dnscrypt_ephemeral_keys = true;

            server_names = cfg.serverNames;
            bootstrap_resolvers = map (
              ip: if lib.hasInfix ":" ip then "[${ip}]:53" else "${ip}:53"
            ) cfg.bootstrapResolvers;

            ipv4_servers = true;
            ipv6_servers = true;
            netprobe_timeout = 0;
            ignore_system_dns = true;

            cache = true;
            cache_size = 4096;
            cache_min_ttl = 60;
            cache_max_ttl = 86400;
            cache_neg_min_ttl = 60;
            cache_neg_max_ttl = 600;
            reject_ttl = 60;

            block_ipv6 = false;

            sources = {
              public-resolvers = {
                urls = [
                  "https://raw.githubusercontent.com/DNSCrypt/dnscrypt-resolvers/master/v3/public-resolvers.md"
                  "https://download.dnscrypt.info/resolvers-list/v3/public-resolvers.md"
                  "https://cdn.jsdelivr.net/gh/DNSCrypt/dnscrypt-resolvers@master/v3/public-resolvers.md"
                ];
                cache_file = "/var/lib/dnscrypt-proxy/public-resolvers.md";
                minisign_key = "RWQf6LRCGA9i53mlYecO4IzT51TGPpvWucNSCh1CBM0QTaLn73Y7GFO3";
                refresh_delay = 73;
              };
              relays = {
                urls = [
                  "https://raw.githubusercontent.com/DNSCrypt/dnscrypt-resolvers/master/v3/relays.md"
                  "https://download.dnscrypt.info/resolvers-list/v3/relays.md"
                  "https://cdn.jsdelivr.net/gh/DNSCrypt/dnscrypt-resolvers@master/v3/relays.md"
                ];
                cache_file = "/var/lib/dnscrypt-proxy/relays.md";
                minisign_key = "RWQf6LRCGA9i53mlYecO4IzT51TGPpvWucNSCh1CBM0QTaLn73Y7GFO3";
                refresh_delay = 73;
              };
            };

            anonymized_dns = {
              skip_incompatible = true;
              direct_cert_fallback = false;
              routes = [
                {
                  server_name = "*";
                  via = cfg.relays;
                }
              ];
            };
          }
          // lib.optionalAttrs (cfg.cloakingRules != { }) {
            cloaking_rules = pkgs.writeText "cloaking-rules.txt" (
              lib.concat_map_attrs_string_sep "\n" (
                domain: targets: "${domain} ${lib.concat_strings_sep " " targets}"
              ) cfg.cloakingRules
            );
          };
        };

        networking = {
          nameservers = [
            "${cfg.address}:${portStr}"
            "[::1]:${portStr}"
          ];
          dhcpcd.extraConfig = "nohook resolv.conf";
          networkmanager = {
            dns = lib.mkForce "none";
            connectionConfig = {
              "ipv4.ignore-auto-dns" = true;
              "ipv6.ignore-auto-dns" = true;
            };
          };

          nftables = {
            enable = true;
            tables.dnscrypt_hardening = {
              family = "inet";
              content = ''
                chain output {
                  type filter hook output priority 0; policy accept;

                  oifname "lo" accept

                  meta skuid ${toString config.users.users.dnscrypt-proxy.uid} udp dport 53 ${
                    lib.optionalString (v4Bootstrap != [ ]) "ip daddr { ${lib.concatStringsSep ", " v4Bootstrap} }"
                  } accept
                  meta skuid ${toString config.users.users.dnscrypt-proxy.uid} tcp dport 53 ${
                    lib.optionalString (v4Bootstrap != [ ]) "ip daddr { ${lib.concatStringsSep ", " v4Bootstrap} }"
                  } accept
                  ${lib.optionalString (v6Bootstrap != [ ]) ''
                    meta skuid ${toString config.users.users.dnscrypt-proxy.uid} udp dport 53 ip6 daddr { ${lib.concatStringsSep ", " v6Bootstrap} } accept
                    meta skuid ${toString config.users.users.dnscrypt-proxy.uid} tcp dport 53 ip6 daddr { ${lib.concatStringsSep ", " v6Bootstrap} } accept
                  ''}

                  udp dport { 53, 853 } counter drop
                  tcp dport { 53, 853 } counter drop
                }
              '';
            };
          };
        };

        services.resolved = {
          enable = true;
          settings.Resolve = {
            Domains = [ "~." ];
            FallbackDNS = [ ];
            DNSOverTLS = "false";
            DNSSEC = "false";
            LLMNR = "false";
            MulticastDNS = "false";
          };
        };

        systemd.services.dnscrypt-proxy.serviceConfig = {
          User = "dnscrypt-proxy";
          Group = "dnscrypt-proxy";
          DynamicUser = lib.mkForce false;
          AmbientCapabilities = lib.mkForce "";
        };
      };
  };
}
