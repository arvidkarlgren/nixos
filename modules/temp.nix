{ lib, pkgs, ... }:
let
  buildDependencies = with pkgs; [
    libdrm
    libxcb
    libX11
    libXrandr
    libXrender
    libxshmfence
    wayland
    wayland-protocols
    xorgproto
  ];
in
{
  boot.kernelParams = [
    "amdgpu.gttsize=11264"
    "ttm.pages_limit=3145728"
  ];

  environment.variables.PKG_CONFIG_PATH = lib.concatStringsSep ":" [
    (lib.makeSearchPathOutput "dev" "lib/pkgconfig" buildDependencies)
    (lib.makeSearchPathOutput "dev" "share/pkgconfig" buildDependencies)
  ];
  environment.variables.CPATH = lib.makeSearchPathOutput "dev" "include" buildDependencies;

  environment.systemPackages = with pkgs; [
    rustup
    unzip
    pkg-config
    ninja
    glslang
    clang
    (runCommand "clang-cl" { } ''
      mkdir -p "$out/bin"
      ln -s ${llvmPackages.clang-unwrapped}/bin/clang-cl "$out/bin/clang-cl"
    '')
    lld
    llvm
    (symlinkJoin {
      name = "mingw-w64-with-thread-runtime";
      paths = [ pkgsCross.mingwW64.stdenv.cc ];
      nativeBuildInputs = [ makeWrapper ];
      postBuild = ''
        for compiler in x86_64-w64-mingw32-gcc x86_64-w64-mingw32-g++; do
          wrapProgram "$out/bin/$compiler" \
            --add-flags "-L${pkgsCross.mingwW64.windows.mcfgthreads}/lib -L${pkgsCross.mingwW64.windows.pthreads}/lib -isystem ${lib.getDev pkgsCross.mingwW64.windows.mcfgthreads}/include"
        done
      '';
    })
    cargo
    gnumake
    flex
    bison
    winetricks
    umu-launcher
    (symlinkJoin {
      name = "wine-with-mesa-libraries";
      paths = [ wineWow64Packages.stable ];
      nativeBuildInputs = [ makeWrapper ];
      postBuild = ''
        wrapProgram "$out/bin/wine" \
          --prefix LD_LIBRARY_PATH : "${lib.makeLibraryPath (buildDependencies ++ [ zlib expat ])}"
      '';
    })
    wayland-scanner
    (symlinkJoin {
      name = "steam-run-with-mesa-libraries";
      paths = [ steam-run ];
      nativeBuildInputs = [ makeWrapper ];
      postBuild = ''
        wrapProgram "$out/bin/steam-run" \
          --prefix LD_LIBRARY_PATH : "${lib.makeLibraryPath (buildDependencies ++ [ zlib expat ])}"
      '';
    })
  ];
}