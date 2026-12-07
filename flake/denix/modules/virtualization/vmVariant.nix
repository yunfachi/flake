{ inputs, ... }: {
  denix.modules."virtualization.vmVariant" = {
    nixos.always = { lib, ... }: {
      virtualisation.vmVariant = {
        virtualisation = {
          memorySize = 1024 * 8;
          cores = 4;

          qemu.options = [
            "-device virtio-vga-gl"
            "-display sdl,gl=on"
            "-audiodev pipewire,id=snd0"
            "-device ich9-intel-hda"
            "-device hda-output,audiodev=snd0"
          ];
        };

        security.nix-secrets.ciMode = {
          enableDangerously = lib.mkForce true;
          usePlaceholders = true;
        };
      };
    };
  };
}
