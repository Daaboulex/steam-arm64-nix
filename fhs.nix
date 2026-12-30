{
  lib,
  buildFHSEnv,
  callPackage,
  replaceVars,
  steam-runtime-arm64,
  steam-runtime-arm64-libs,
  runCommand,
  locales ? [ ],
  extraPackages ? [ ],
}:
let
  guestLocales = callPackage ./guest-locales.nix { inherit locales; };
  guestRun = runCommand "steam-arm64-guest-run" { } ''
    install -Dm755 ${replaceVars ./guest-run.sh { dbusConf = "${./session-bus.conf}"; }} "$out"
  '';
in
buildFHSEnv {
  name = "steam-arm64-fhs";

  multiArch = false;

  targetPkgs =
    pkgs:
    with pkgs;
    [
      bash
      coreutils
      file
      lsb-release
      lsof
      pciutils
      python3
      usbutils
      xdg-utils
      xz
      zenity

      glibc
      libxcrypt
      libGL
      libdrm
      libgbm
      libva
      vulkan-loader
      udev
      libudev0-shim
      libcap
      networkmanager

      libasyncns
      bzip2
      glib
      ibus
      libogg
      libvorbis
      libvpx
      libsndfile
      openal
      libvdpau
      pipewire
      libopus
      flac
      libsamplerate

      SDL2

      libx11
      libice
      libsm
      libxcomposite
      libxdamage
      libxinerama
      libxtst
      libxext
      libxfixes
      libxi
      libxrandr
      libxrender
      libxscrnsaver
      libxcb
      libxkbcommon
      libxcursor
      libxau
      libxdmcp
      libxshmfence
      libxft
      libxt
      libxmu
      libxpm
      libxxf86vm
      xcbutil
      xcbutilimage
      xcbutilkeysyms
      xcbutilrenderutil
      xcbutilwm
      wayland
      libdecor

      libpng
      libjpeg_turbo
      libtiff
      libwebp
      pixman
      harfbuzz
      fribidi
      libthai
      libdatrie
      graphite2
      icu

      curl
      openssl
      gnutls
      nettle
      libidn2
      libpsl
      libssh2

      zlib
      zstd
      lz4
      brotli

      libusb1
      libevdev
      libinput
      libwacom
      libgudev

      alsa-lib
      libpulseaudio
      nss
      nspr
      at-spi2-atk
      cairo
      pango
      gtk3
      gdk-pixbuf
      cups
      dbus
      expat
      fontconfig
      freetype
      libnotify
      libsecret
      sqlite
      dconf
      libxml2
      json-glib
      libepoxy
      glew
      libbsd
      fuse3
      (lib.hiPrio steam-runtime-arm64-libs)

      ffmpeg_7
      nghttp2
      speechd

      (callPackage ./steamos-stubs.nix {
        shutdown = ''
          client="''${STEAM_ARM64_ROOT:?steamos-session-select runs inside steam-arm64, which sets STEAM_ARM64_ROOT}/steamrtarm64/steam"
          if [ ! -x "$client" ]; then
            echo "steamos-session-select: no client at $client" >&2
            exit 1
          fi
          exec "$client" -shutdown
        '';
      })
    ]
    ++ extraPackages;
  profile = ''
    unset GIO_EXTRA_MODULES
    unset GDK_PIXBUF_MODULE_FILE
    export SDL_JOYSTICK_DISABLE_UDEV=1
    export PATH="${steam-runtime-arm64}/bin:$PATH"
    export FUSERMOUNT_PROG=/usr/bin/fusermount3
    export GTK_IM_MODULE=xim
    export __EGL_VENDOR_LIBRARY_DIRS=/run/opengl-driver/share/glvnd/egl_vendor.d
    export LIBVA_DRIVERS_PATH=/run/opengl-driver/lib/dri
    export VDPAU_DRIVER_PATH=/run/opengl-driver/lib/vdpau
    ${lib.optionalString (locales != [ ]) "export LOCPATH=${guestLocales}"}

    if [ -z ''${TZ+x} ]; then
      if new_TZ=$(readlink -f /etc/localtime | grep -P -o '(?<=/zoneinfo/).*$'); then
        export TZ="$new_TZ"
      fi
    fi
  '';

  runScript = "${guestRun}";

  meta = {
    description = "The filesystem layout Valve's aarch64 client expects, with its loader and libraries";
    homepage = "https://store.steampowered.com/";
    license = lib.licenses.unfree;
    platforms = [ "aarch64-linux" ];
  };
}
