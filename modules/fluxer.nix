{ ... }:
{
  services.flatpak = {
    enable = true;
    packages = [ "app.fluxer.Fluxer" ];
  };
}