final: prev: {
  muvm = final.callPackage ./muvm-patched.nix { inherit (prev) muvm; };
  steam-arm64-client = final.callPackage ./package.nix { channel = "stable"; };
  steam-arm64-client-beta = final.callPackage ./package.nix { channel = "publicbeta"; };
  steam-runtime-arm64 = final.callPackage ./runtime.nix { };
  steam-runtime-arm64-libs = final.callPackage ./runtime-libs.nix { };
  steam-arm64-fhs = final.callPackage ./fhs.nix { };
  steam-x86-rootfs = final.callPackage ./fex-rootfs-x86.nix { };
  fex-emulator-x86 = final.callPackage ./fex-emulator-x86.nix { };
  steam-x86-fhs = final.callPackage ./fhs-x86.nix { steam-x86-entry = final.steam-unwrapped; };
  steam-x86 = final.callPackage ./launcher-x86.nix { };
  steam-arm64 = final.callPackage ./launcher.nix { channel = "stable"; };
  steam-arm64-beta = final.callPackage ./launcher.nix {
    channel = "publicbeta";
    steam-arm64-client = final.steam-arm64-client-beta;
  };
}
