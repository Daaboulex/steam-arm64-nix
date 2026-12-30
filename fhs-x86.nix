{
  lib,
  buildFHSEnv,
  callPackage,
  replaceVars,
  runCommand,
  fex,
  steam-x86-entry,
  fex-emulator-x86,
  locales ? [ ],
}:
let
  guestLocales = callPackage ./guest-locales.nix { inherit locales; };
  guestRun = runCommand "steam-x86-guest-run" { } ''
    install -Dm755 ${
      replaceVars ./guest-run-x86.sh {
        fex = "${fex}/bin/FEX";
        steam = "${steam-x86-entry}/bin/steam";
        dbusConf = "${./session-bus.conf}";
        appconfig = "${fex-emulator-x86}/share/fex-emu/AppConfig";
      }
    } "$out"
  '';
in
buildFHSEnv {
  name = "steam-x86-fhs";
  multiArch = false;

  targetPkgs =
    pkgs: with pkgs; [
      bash
      coreutils
      dbus
      fex
      glibc
      file
      lsb-release
      pciutils
      xz

      (callPackage ./steamos-stubs.nix {
        shutdown = "exec ${fex}/bin/FEX /usr/bin/bash ${steam-x86-entry}/bin/steam -shutdown";
      })
    ];

  extraBwrapArgs = [
    "--bind-try"
    "/run/fex-emu"
    "/run/fex-emu"
  ];

  profile = ''
    unset GDK_PIXBUF_MODULE_FILE
    ${lib.optionalString (locales != [ ]) "export LOCPATH=${guestLocales}"}
  '';

  runScript = "${guestRun}";

  meta = {
    description = "The aarch64 FHS layout pressure-vessel needs, with FEX, so the x86 client's webhelper container runs";
    homepage = "https://store.steampowered.com/";
    license = lib.licenses.unfree;
    platforms = [ "aarch64-linux" ];
  };
}
