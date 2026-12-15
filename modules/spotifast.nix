{ pkgs, ... }:
{
  services.flatpak = {
    enable = true;
    packages = [
      rec {
        appId = "rocks.spotifast.Spotifast";
        sha256 = "sha256-gMDHZz1sW/s994DfhDbBPXldMsaflwWRuHOXRopGX+k=";
        bundle = "${pkgs.fetchurl {
          url = "https://github.com/crmne/spotifast/releases/download/v0.18.0/spotifast-v0.18.0-x86_64.flatpak";
          inherit sha256;
        }}";
      }
    ];
  };

  # This can be disabled after pairing Soloist.
  # networking.firewall.allowedUDPPorts = [ 5353 ];
}