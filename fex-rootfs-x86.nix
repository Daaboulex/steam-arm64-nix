{ lib, fetchurl }:
let
  src = import ./rootfs-source.nix;
in
fetchurl {
  name = "steam-x86-fedora-rootfs.ero";
  inherit (src) url hash;
  meta = {
    description = "FEX's Fedora image, the x86 system that Steam's x86 client runs in";
    homepage = "https://fex-emu.com/";
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    platforms = [ "aarch64-linux" ];
  };
}
