{ pkgs, ... }:
{
  environment.systemPackages = [
    (pkgs.python3.withPackages (pythonPackages: [
      pythonPackages.pip
      pythonPackages.pandas
      pythonPackages.matplotlib
      # Add more packages here
    ]))
  ];
}