{ config, lib, pkgs, ... }:
let
  script = name: runtimeInputs: pkgs.writeShellApplication {
    inherit name runtimeInputs;
    text = builtins.readFile ../scripts/gamescope-session/${name}.sh;
  };
in
{
  environment.systemPackages = [
    (script "gamescope-session" [ ])
    (script "gamescope-session-steam" [ config.programs.steam.package ])
    (script "steamos-session-select" [ config.programs.steam.package ])
  ];

  services.logind.settings.Login = {
    NAutoVTs = 6;
    ReserveVT = 5;
  };

  systemd.services."getty@tty5" = {
    overrideStrategy = "asDropin";
    serviceConfig.ExecStart = [
      ""
      "${lib.getExe' pkgs.util-linux "agetty"} --login-program ${config.services.getty.loginProgram} --issue-file /etc/issue:/etc/issue.d:/run/issue:/run/issue.d --autologin bente --noclear --keep-baud %I 115200,38400,9600 $TERM"
    ];
  };

  programs.bash.loginShellInit = ''
    if [[ "$USER" == bente && "$(tty)" == /dev/tty5 ]]; then
      if ! gamescope-session; then
        echo "Gamescope session failed; run gamescope-session to retry." >&2
      fi
    fi
  '';
}
