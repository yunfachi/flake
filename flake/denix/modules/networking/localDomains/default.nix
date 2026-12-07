{
  delib,
  hosts,
  lib,
  ...
}:
{
  denix.modules."networking.localDomains" = { cfg, myconfig, ... }: {
    options = with delib; {
      enable = boolOption true;
      domain = strOption "ynf.local";
    };

    myconfig.ifEnabled = {
      networking.dnscrypt.cloakingRules = lib.concatMapAttrs (
        name: value:
        lib.optionalAttrs (value.vpnAddress != null) { "${name}.${cfg.domain}" = [ value.vpnAddress ]; }
      ) hosts;
    };
  };
}
