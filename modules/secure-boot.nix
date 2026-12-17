{ lib, inputs, pkgs, ... }:

{
  imports = [
    inputs.lanzaboote.nixosModules.lanzaboote
  ];

  environment.systemPackages = [
    pkgs.sbctl
  ];

  boot = {
    loader.systemd-boot.enable = lib.mkForce false;

    lanzaboote = {
      enable = true;

      # Keep rollback entries without filling icebox's 511 MiB EFI partition.
      configurationLimit = 6;
      pkiBundle = "/var/lib/sbctl";
    };
  };
}

