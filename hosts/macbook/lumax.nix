# Lumax - Self-hosted macOS game stream host for Moonlight (Sunshine fork)
# https://github.com/saxlamen/Lumax
#
# Native macOS app (Apple Silicon) distributed as a signed & notarized .zip archive.
{
  stdenvNoCC,
  fetchurl,
  unzip,
  lib,
}:
stdenvNoCC.mkDerivation rec {
  pname = "lumax";
  version = "1.0.6";

  src = fetchurl {
    url = "https://github.com/saxlamen/Lumax/releases/download/v${version}/Lumax-macOS-arm64.zip";
    sha256 = "e6491816400480f2de5fb147520c264dd33ec466d63742d58c8349fca855f0d5";
  };

  nativeBuildInputs = [unzip];

  unpackPhase = ''
    unzip -q $src -d extracted
  '';

  sourceRoot = "extracted";

  installPhase = ''
    runHook preInstall
    mkdir -p "$out/Applications"
    app_bundle="$(find . -maxdepth 2 -name '*.app' -type d | head -n 1)"
    cp -pR "$app_bundle" "$out/Applications/"
    runHook postInstall
  '';

  meta = with lib; {
    description = "Self-hosted macOS game stream host for Moonlight with native virtual displays";
    homepage = "https://github.com/saxlamen/Lumax";
    license = licenses.gpl3Only;
    platforms = ["aarch64-darwin"];
    sourceProvenance = with sourceTypes; [binaryNativeCode];
  };
}
