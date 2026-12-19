{ pkgs, ... }:
{
  environment.systemPackages = [
    (pkgs.python3.withPackages (pythonPackages: [
      pythonPackages.pip
      pythonPackages.pandas
      pythonPackages.matplotlib
      pythonPackages.numpy
      pythonPackages.scipy
      # Add more packages here
    ]))
  ];
}