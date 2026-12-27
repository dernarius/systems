# PCEE2: the current PCSX2 as a libretro core, for ./retroarch.nix. Not in
# nixpkgs (whose `pcsx2` core is LRPS2, a fork of an older PCSX2). RetroArch's
# Core Downloader has the same core for Android, built nightly.
#
# To update: bump both revs (`git ls-tree <rev> 3rdparty/pcsx2_patches` has the
# second one), the version (PCSX2's, from pcee2-libretro/upstream.version) and
# the hashes.
{
  lib,
  llvmPackages,
  fetchFromGitHub,
  cmake,
  ninja,
  pkg-config,
  python3,
  zip,
  curl,
  dbus,
  fontconfig,
  freetype,
  libbacktrace,
  libjpeg,
  libpcap,
  libpng,
  libwebp,
  lz4,
  plutosvg,
  plutovg,
  rapidyaml,
  sdl3,
  shaderc,
  udev,
  zlib,
  zstd,
}:

let
  patches = fetchFromGitHub {
    owner = "PCSX2";
    repo = "pcsx2_patches";
    rev = "9f82a4d2b8a2aaf83807421f18d5d30263ea826c";
    hash = "sha256-7GawMzDj8uxKmaKnrilUCZJr5DsxEF94E8d13yoP8qY=";
  };
in
# PCSX2 only supports clang
llvmPackages.stdenv.mkDerivation {
  pname = "libretro-pcee2";
  version = "2.9.138-unstable-2026-12-26";

  src = fetchFromGitHub {
    owner = "WizzardSK";
    repo = "pcee2-libretro";
    rev = "e59d9898dd10a228f239b7aeb712fc0319126b9e";
    hash = "sha256-O8wkdUK70/zLeDpTayJWkGJ6WL5BchhEk71eN6J6pR8=";
  };

  # a submodule; gets built into the core
  postPatch = ''
    rm -rf 3rdparty/pcsx2_patches
    cp -r --no-preserve=mode ${patches} 3rdparty/pcsx2_patches
  '';

  nativeBuildInputs = [
    cmake
    ninja
    pkg-config
    python3
    zip
  ];

  buildInputs = [
    curl
    dbus
    fontconfig
    freetype
    libbacktrace
    libjpeg
    libpcap
    libpng
    libwebp
    lz4
    plutosvg
    plutovg
    rapidyaml
    sdl3
    shaderc
    udev
    zlib
    zstd
  ];

  strictDeps = true;

  cmakeFlags = [
    (lib.cmakeBool "ENABLE_LIBRETRO" true)
    (lib.cmakeBool "ENABLE_QT_UI" false)
    (lib.cmakeBool "ENABLE_TESTS" false)
    # picks SSE4/AVX/AVX2 at run time instead of -march=native
    (lib.cmakeBool "DISABLE_ADVANCE_SIMD" true)
  ];

  ninjaFlags = [ "pcee2_libretro" ];

  installPhase = ''
    runHook preInstall
    install -Dt $out/lib/retroarch/cores bin/pcee2_libretro.so
    install -Dt $out/share/retroarch/cores ../pcee2-libretro/pcee2_libretro.info
    runHook postInstall
  '';

  # dlopen()ed by the core
  postFixup = ''
    patchelf --add-rpath ${lib.getLib shaderc}/lib $out/lib/retroarch/cores/pcee2_libretro.so
  '';

  # what wrapRetroArch wants of a core
  passthru = {
    core = "pcee2";
    libretroCore = "/lib/retroarch/cores";
  };

  meta = {
    description = "Libretro port of current PCSX2";
    homepage = "https://github.com/WizzardSK/pcee2-libretro";
    license = lib.licenses.gpl3Plus;
    platforms = [ "x86_64-linux" ];
  };
}
