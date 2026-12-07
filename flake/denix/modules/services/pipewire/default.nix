{ delib, host, ... }: {
  denix.modules."services.pipewire" = {
    options = with delib; {
      enable = boolOption host.isDesktop;
    };

    nixos.ifEnabled = { pkgs, ... }: {
      security.rtkit.enable = true;

      environment.systemPackages = with pkgs; [
        pavucontrol
        helvum
      ];

      services.pipewire = {
        enable = true;

        alsa.enable = true;
        alsa.support32Bit = true;
        pulse.enable = true;
        jack.enable = true;

        extraConfig.pipewire."92-flac-dac" = {
          "context.properties" = {
            "default.clock.rate" = 48000;
            "default.clock.allowed-rates" = [
              44100
              48000
              88200
              96000
              176400
              192000
              352800
              384000
            ];
          };
        };

        extraConfig.pipewire-pulse."92-pulse-resample" = {
          "stream.properties" = {
            "resample.quality" = 15;
          };
        };
      };

      services.pulseaudio.enable = false;
    };
  };
}
