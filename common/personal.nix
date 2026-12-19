{ config, lib, nix-flatpak, pkgs, ... }:
let
  # Prefer local routes when the LAN overlaps the Tailscale-advertised 10.22.0.0/16 subnet.
  syncLocalTailscaleRoute = pkgs.writeShellApplication {
    name = "sync-local-tailscale-route";
    runtimeInputs = [ pkgs.iproute2 pkgs.jq pkgs.util-linux ];
    text = ''
      exec 9>/run/sync-local-tailscale-route.lock
      flock 9

      ip -4 rule del priority 5260 to 10.22.0.0/16 lookup main suppress_prefixlength 0 2>/dev/null || true
      if ip -j -4 address show up scope global | jq -e '
        any(.[] | select(.ifname != "tailscale0") | .addr_info[]?;
          .family == "inet" and (.local | startswith("10.22.")))
      ' > /dev/null; then
        ip -4 rule add priority 5260 to 10.22.0.0/16 lookup main suppress_prefixlength 0
      fi
    '';
  };
in
{
  imports = [
    nix-flatpak.nixosModules.nix-flatpak
    ../modules/fluxer.nix
    ../modules/firefox.nix
    ../modules/kde.nix
    ../modules/obs-studio.nix
    ../modules/plymouth.nix
    ../modules/python.nix
    ../modules/spotifast.nix
    ../modules/windows-remote.nix
  ];

  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;

  i18n.defaultLocale = "en_SE.UTF-8";

  home-manager.useGlobalPkgs = true;
  home-manager.useUserPackages = true;
  home-manager.backupFileExtension = "backup";

  home-manager.users.arvid = { config, lib, ... }: {
    # Orcaslicer dotfiles
    xdg.configFile."OrcaSlicer/user".source =
      config.lib.file.mkOutOfStoreSymlink "/home/arvid/nixos/dotfiles/orcaslicer/user";

    home.activation.seedOrcaSlicerConfig = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      run mkdir -p ${lib.escapeShellArg "${config.xdg.configHome}/OrcaSlicer"}
      run cp -n ${lib.escapeShellArg "${config.home.homeDirectory}/nixos/dotfiles/orcaslicer/OrcaSlicer.conf"} ${lib.escapeShellArg "${config.xdg.configHome}/OrcaSlicer/OrcaSlicer.conf"}
    '';

    programs.plasma.shortcuts."org.kde.dolphin.desktop"."_launch" = "Meta+F";
  };

  boot.consoleLogLevel = 3;
  boot.kernelParams = [
    "quiet"
    "rd.udev.log_level=3"
    "rd.systemd.show_status=auto"
  ];

  virtualisation.docker.enable = true;
  virtualisation.podman.enable = true;

  nix.gc = {
    automatic = true;
    dates = "weekly";
    options = "--delete-older-than 30d";
  };

  programs.gamescope.enable = true;

  networking.networkmanager = {
    enable = true;
    dispatcherScripts = [ { source = lib.getExe syncLocalTailscaleRoute; } ];
    ensureProfiles = {
      environmentFiles = [ config.sops.secrets."wifi/networkmanager".path ];
      profiles.Grannens_Wifi = import ../modules/wifi-profile.nix {
        id = "Grannens_Wifi";
        ssid = "$WIFI_SSID";
        psk = "$WIFI_PSK";
      };
    };
  };

  systemd.services.NetworkManager-ensure-profiles.restartTriggers = [
    config.sops.secrets."wifi/networkmanager".sopsFileHash
  ];

  systemd.services.sync-local-tailscale-route = {
    description = "Prefer local routes for the overlapping Tailscale subnet";
    wantedBy = [ "multi-user.target" ];
    after = [ "NetworkManager.service" ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      ExecStart = lib.getExe syncLocalTailscaleRoute;
      ExecStop = "-${pkgs.iproute2}/bin/ip -4 rule del priority 5260 to 10.22.0.0/16 lookup main suppress_prefixlength 0";
    };
  };

  services.tailscale = {
    enable = true;
    useRoutingFeatures = "client";
    authKeyFile = config.sops.secrets."tailscale/oauth".path;
    extraUpFlags = [
      "--advertise-tags=tag:personal"
      "--accept-routes"
      "--accept-dns"
      "--operator=arvid"
    ];
    extraSetFlags = [
      "--accept-routes"
      "--accept-dns"
      "--operator=arvid"
    ];
  };

  systemd.services.tailscaled-autoconnect = {
    serviceConfig = {
      RuntimeDirectory = "tailscale-auth";
      RuntimeDirectoryMode = "0700";
    };
    script = lib.mkForce ''
      set -euo pipefail
      key_file="$RUNTIME_DIRECTORY/auth-key"
      trap 'rm -f "$key_file"' EXIT

      while true; do
        state="$(tailscale status --json --peers=false | jq -r '.BackendState')"
        case "$state" in
          NeedsLogin|NeedsMachineAuth|Stopped)
            umask 077
            printf '%s?ephemeral=false' "$(cat ${config.sops.secrets."tailscale/oauth".path})" > "$key_file"
            tailscale up --auth-key="file:$key_file" ${lib.escapeShellArgs config.services.tailscale.extraUpFlags}
            rm -f "$key_file"
            ;;
          Running)
            systemd-notify --ready
            exit 0
            ;;
          *)
            echo "Waiting for Tailscale: $state"
            ;;
        esac
        sleep 1
      done
    '';
  };

  fileSystems."/mnt/files" = {
    device = "//nas1.kv.internal/files";
    fsType = "cifs";
    options = [
      "_netdev"
      "nofail"
      "x-systemd.automount"
      "x-systemd.idle-timeout=60s"
      "x-systemd.mount-timeout=10s"
      "credentials=${config.sops.secrets."smb/credentials".path}"
      "uid=arvid"
      "gid=users"
      "forceuid"
      "forcegid"
      "dir_mode=0770"
      "file_mode=0660"
      "soft"
    ];
  };

  environment.systemPackages = with pkgs; [
    alacritty
    audacity_3
    bitwarden-cli
    blender
    cifs-utils
    discord
    element-desktop
    ffmpeg
    filen-cli
    # Filen 3.0.53 calls an Electron API removed in Electron 45.
    (if filen-desktop.version == "3.0.53" then
      filen-desktop.overrideAttrs (old: {
        postPatch = old.postPatch + ''
          substituteInPlace src/index.ts \
            --replace-fail 'process.platform === "linux" ? app.isUnityRunning() : false' \
              'process.platform === "linux" && typeof app.isUnityRunning === "function" ? app.isUnityRunning() : false'
        '';
      })
    else filen-desktop)
    freecad
    freetube
    inkscape
    libreoffice-qt6
    faugus-launcher
    mangohud
    nextcloud-client
    orca-slicer
    rustdesk-flutter
    signal-desktop
    sops
    yt-dlp
    spotify
    (if lib.versionOlder trilium-desktop.version "0.107.0" then
      (trilium-desktop.override { electron_44 = electron_45; }).overrideAttrs (_: {
        version = "0.107.0";
        src = fetchurl {
          url = "https://github.com/TriliumNext/Trilium/releases/download/v0.107.0/TriliumNotes-v0.107.0-linux-x64.zip";
          hash = "sha256-pv6WquROAy8YJFLC7zmm/VZGIVO/FRvQu6ezvgaTebo=";
        };
      })
    else trilium-desktop)
    veracrypt
    vlc
    vscode
    xhost
  ];

  users.mutableUsers = false;

  users.users.arvid = {
    isNormalUser = true;
    home = "/home/arvid";
    createHome = true;
    extraGroups = [ "wheel" "docker" ];
  };

  sops.secrets."passwords/arvid" = {
    sopsFile = ../secrets/personal.yaml;
    neededForUsers = true;
  };
  users.users.arvid.hashedPasswordFile = config.sops.secrets."passwords/arvid".path;

  sops.secrets."passwords/root" = {
    sopsFile = ../secrets/personal.yaml;
    neededForUsers = true;
  };
  users.users.root.hashedPasswordFile = config.sops.secrets."passwords/root".path;

  sops.secrets."smb/credentials" = {
    sopsFile = ../secrets/personal.yaml;
    mode = "0400";
  };

  sops.secrets."tailscale/oauth" = {
    sopsFile = ../secrets/personal.yaml;
    mode = "0400";
  };

  sops.secrets."wifi/networkmanager" = {
    sopsFile = ../secrets/personal.yaml;
    mode = "0400";
  };

  sops.secrets."age/personal" = {
    sopsFile = ../secrets/personal.yaml;
    path = "/home/arvid/.config/sops/age/keys.txt";
    owner = "arvid";
    group = "users";
    mode = "0400";
  };

  systemd.tmpfiles.rules = [
    "d /home/arvid/.config/sops/age 0700 arvid users -"
    "d /home/arvid/.ssh 0700 arvid users -"
    "d /home/arvid/git - arvid users -"
    "d /home/arvid/filerun 0700 arvid users -"
    "d /home/arvid/filen 0700 arvid users -"
  ];
}
