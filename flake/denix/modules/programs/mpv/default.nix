{
  delib,
  host,
  inputs,
  self,
  ...
}:
{
  perSystem = { pkgs, ... }: {
    packages.mpv =
      (inputs.wrappers.wrapperModules.mpv.apply {
        inherit pkgs;

        scripts = with pkgs.mpvScripts; [
          modernz
          thumbfast
          sponsorblock
          mpris
          mpvacious
        ];

        "mpv.conf".content = ''
          osc=no
          border=no

          script-opts-append=modernz-layout=default
          script-opts-append=modernz-icon_theme=material
          script-opts-append=modernz-icon_style=mixed
        '';

        "input.conf".content = ''
          RIGHT seek 5
          LEFT seek -5
        '';
      }).wrapper;
  };

  denix.modules."programs.mpv" = { cfg, ... }: {
    options = with delib; { pkgs, ... }: {
      enable = boolOption host.guiFeatured;

      package = packageOption self.packages.${pkgs.stdenv.hostPlatform.system}.mpv;
    };

    nixos.ifEnabled = {
      environment.systemPackages = [ cfg.package ];
    };
  };
}
