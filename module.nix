{
  config,
  lib,
  pkgs,
  options,
  utils,
  ...
}:
let
  cfg = config.programs.steam-arm64;
  granules = {
    "4K" = 4096;
    "16K" = 16384;
    "64K" = 65536;
  };
  inherit (config.boot.kernelPackages) kernel;
  kernelStates =
    name:
    lib.hasAttrByPath [ "configfile" "structuredConfig" "ARM64_${name}_PAGES" "tristate" ] kernel
    && kernel.configfile.structuredConfig."ARM64_${name}_PAGES".tristate == "y";
  kernelPageSizes = lib.attrValues (lib.filterAttrs (name: _: kernelStates name) granules);
  pageSize = if options.programs.steam-arm64.pageSize.isDefined then cfg.pageSize else null;
  pageSizeText =
    if pageSize == null then "an unknown page size" else "${toString pageSize}-byte pages";
  host = pageSize == 4096;
  fexOnHost = host || cfg.pageSwitch != null;
  fexRootfs = "/run/fex-emu/rootfs";
  ports = import ./ports.nix;
  portText =
    feature:
    lib.concatStringsSep ", " (
      map (p: "TCP ${toString p}") feature.tcp
      ++ map (p: "UDP ${toString p}") feature.udp
      ++ map (r: "UDP ${toString r.from} to ${toString r.to}") feature.udpRanges
    );
  openFirewall =
    feature: what:
    lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "open ${portText ports.${feature}} and the discovery port ${portText ports.discovery} on the host's firewall for ${what}: the ports nixpkgs' programs.steam opens for the same option. Both launchers publish the same ports out of muvm's guest, from the one list in ports.nix";
    };
  anyFirewall = cfg.remotePlay.openFirewall || cfg.localNetworkGameTransfers.openFirewall;
  openedPorts =
    proto:
    lib.optionals anyFirewall ports.discovery.${proto}
    ++ lib.optionals cfg.remotePlay.openFirewall ports.remotePlay.${proto}
    ++
      lib.optionals cfg.localNetworkGameTransfers.openFirewall
        ports.localNetworkGameTransfers.${proto};
  elfMagics = {
    FEX-x86_64 = utils.binfmtMagics.x86_64-linux;
    FEX-i386 = utils.binfmtMagics.i386-linux;
  };
  registration = magic: {
    inherit (magic) magicOrExtension mask;
    interpreter = "${pkgs.fex}/bin/FEX";
    preserveArgvZero = true;
    openBinary = true;
    matchCredentials = true;
    fixBinary = true;
    wrapInterpreterInShell = false;
  };
  handlersOf =
    magic:
    lib.attrNames (
      lib.filterAttrs (
        _: r: r.magicOrExtension == magic.magicOrExtension
      ) config.boot.binfmt.registrations
    );
  crowdedMagics = lib.filterAttrs (_: magic: lib.length (handlersOf magic) != 1) elfMagics;
  steam-arm64-gamescope =
    let
      exports = lib.mapAttrsToList (n: v: "export ${n}=${v}") cfg.gamescopeSession.env;
    in
    pkgs.writeShellScriptBin "steam-arm64-gamescope" ''
      ${lib.concatStringsSep "\n" exports}
      gamescope --steam ${toString cfg.gamescopeSession.args} -- ${lib.getExe cfg.package} ${toString cfg.gamescopeSession.steamArgs}
    '';
  gamescopeSessionFile =
    (pkgs.writeTextDir "share/wayland-sessions/steam-arm64.desktop" ''
      [Desktop Entry]
      Name=Steam (ARM64)
      Comment=Valve's aarch64 Steam client in a gamescope session
      Exec=${lib.getExe steam-arm64-gamescope}
      Type=Application
    '').overrideAttrs
      (_: {
        passthru.providedSessions = [ "steam-arm64" ];
      });
  forHost =
    launcher: fhs: tools: fhsArguments:
    launcher.override (prev: {
      guest = !host;
      inherit (cfg) pageSwitch;
      extraCompatTools = tools;
      ${fhs} = prev.${fhs}.override ({ locales = config.i18n.supportedLocales; } // fhsArguments);
    });
in
{
  options.programs.steam-arm64 = {
    enable = lib.mkEnableOption "Valve's aarch64 Steam client: straight on the host on a 4K kernel; on a 16K or 64K kernel on the host when pageSwitch gives it 4K pages at launch, otherwise inside muvm's 4K-page guest";
    package = lib.mkOption {
      type = lib.types.package;
      default = pkgs.steam-arm64;
      defaultText = lib.literalExpression "pkgs.steam-arm64";
      apply =
        launcher:
        forHost launcher "steam-arm64-fhs" cfg.extraCompatPackages { inherit (cfg) extraPackages; };
      description = "the native client's launcher from this flake's overlay; pkgs.steam-arm64-beta pins Valve's publicbeta channel. The module rebuilds it for the kernel's page size, with extraCompatPackages and extraPackages, and with the host's i18n.supportedLocales, which its FHS builds as directory-format locales and names in LOCPATH";
    };
    pageSize = lib.mkOption {
      type = lib.types.enum (lib.attrValues granules);
      description = "the kernel's page size in bytes, which decides whether the clients run on the host (4096) or inside muvm's guest. Derived from the kernel's configuration when it states ARM64_4K_PAGES, ARM64_16K_PAGES or ARM64_64K_PAGES; state it only when the kernel does not, with the value getconf PAGESIZE prints";
    };
    pageSwitch = lib.mkOption {
      type = lib.types.nullOr lib.types.package;
      default = null;
      description = "a program that runs a command with 4K pages on a kernel whose own pages are larger, called as `<program> 4k <command> <args>`, as a kernel built with per-program page sizes may provide one. This package ships no such program and names none to use. Each launch first asks it for 4K pages and runs the clients on the host only when a program started through it reports 4096; otherwise they run in muvm's guest as without it. Null, the default, adds nothing to the closure";
    };
    hostBinfmt = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "register FEX as the host's x86-64 and i386 binfmt handler (FEX-x86_64 and FEX-i386, opened at registration so x86 binaries still run inside pressure-vessel's containers), mount the FEX rootfs at /run/fex-emu/rootfs and set FEX_ROOTFS session-wide: what x86 games, x86 Proton and steam-x86 need on a 4K-page host. On the other page sizes muvm's guest does all of this itself";
    };
    extraPackages = lib.mkOption {
      type = lib.types.listOf lib.types.package;
      default = [ ];
      example = lib.literalExpression "[ pkgs.gamescope pkgs.mangohud ]";
      description = "packages added to the environment the native client and its games run in, on the host or inside muvm's guest, as programs.steam.extraPackages takes them; a tool a game's launch options start, such as gamescope, goes here";
    };
    extraCompatPackages = lib.mkOption {
      type = lib.types.listOf lib.types.package;
      default = [ ];
      description = "aarch64 compatibility tools for the native client's dropdown, each with a steamcompattool output or a compatibilitytool.vdf at its root, as programs.steam.extraCompatPackages takes them";
    };
    gamescopeSession = {
      enable = lib.mkEnableOption "a gamescope session running the native client, offered by the display manager as Steam (ARM64), and the steam-arm64-gamescope command that starts the same pair, nested in a desktop when run from one; programs.steam.gamescopeSession's counterpart. It turns on programs.gamescope, whose gamescope this flake's overlay patches to use a GPU with no display of its own, as Apple's under Asahi";
      args = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [ ];
        description = "arguments passed to gamescope for the session, as programs.steam.gamescopeSession.args takes them";
      };
      env = lib.mkOption {
        type = lib.types.attrsOf lib.types.str;
        default = { };
        description = "environment variables exported before gamescope starts, as programs.steam.gamescopeSession.env takes them";
      };
      steamArgs = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [
          "-tenfoot"
          "-pipewire-dmabuf"
        ];
        description = "arguments passed to the native client for the session; the default is programs.steam.gamescopeSession.steamArgs' own, Big Picture with PipeWire's DMA-BUF capture";
      };
    };
    remotePlay.openFirewall = openFirewall "remotePlay" "Remote Play and Steam Link, whose discovery broadcast cannot leave the guest, so a LAN device reaches this client through these ports alone";
    localNetworkGameTransfers.openFirewall = openFirewall "localNetworkGameTransfers" "game transfers from another Steam client on the LAN";
    x86 = {
      enable = lib.mkEnableOption "Valve's x86-64 Steam client beside the native one, translated by FEX: inside muvm's guest off a 4K kernel, under the host's FEX on one";
      package = lib.mkOption {
        type = lib.types.package;
        default = pkgs.steam-x86;
        defaultText = lib.literalExpression "pkgs.steam-x86";
        apply = launcher: forHost launcher "steam-x86-fhs" cfg.x86.extraCompatPackages { };
        description = "the x86 client's launcher from this flake's overlay, rebuilt by the module for the kernel's page size, with x86.extraCompatPackages, and with the host's i18n.supportedLocales, which its FHS builds as directory-format locales and names in LOCPATH";
      };
      extraCompatPackages = lib.mkOption {
        type = lib.types.listOf lib.types.package;
        default = [ ];
        description = "x86-64 compatibility tools for the x86 client's dropdown, built as aarch64-linux derivations (a prebuilt tarball runs nothing at build time, so it needs no x86 builder)";
      };
    };
  };

  config = lib.mkIf cfg.enable {
    programs.steam-arm64.pageSize = lib.mkIf (lib.length kernelPageSizes == 1) (
      lib.mkDefault (lib.head kernelPageSizes)
    );

    assertions = [
      {
        assertion = pkgs.stdenv.hostPlatform.isAarch64;
        message = "programs.steam-arm64: Valve ships this client for aarch64 only; on x86-64 use programs.steam";
      }
      {
        assertion = pkgs ? steam-arm64 && pkgs ? steam-x86 && pkgs ? steam-x86-rootfs;
        message = "programs.steam-arm64: nixpkgs.overlays lacks steam-arm64-nix's overlays.default, which provides steam-arm64, steam-x86 and steam-x86-rootfs";
      }
      {
        assertion = pageSize != null && lib.all (k: k == pageSize) kernelPageSizes;
        message =
          if pageSize == null then
            "programs.steam-arm64.pageSize: the kernel's configuration (${kernel.name}) states ${
              if kernelPageSizes == [ ] then "no ARM64_*_PAGES" else "more than one ARM64_*_PAGES"
            }; state the page size getconf PAGESIZE prints"
          else
            "programs.steam-arm64.pageSize = ${toString pageSize} contradicts the kernel's configuration (${kernel.name}), which states ${
              lib.concatMapStringsSep " and " toString kernelPageSizes
            }";
      }
      {
        assertion = cfg.pageSwitch != null -> !host;
        message = "programs.steam-arm64.pageSwitch: this kernel already uses 4K pages, so the clients run on the host and the switch would never be asked; drop it";
      }
      {
        assertion = cfg.hostBinfmt -> fexOnHost;
        message = "programs.steam-arm64.hostBinfmt: FEX needs 4K pages and this kernel uses ${pageSizeText} with no pageSwitch to give a program 4K pages; off 4K the clients run inside muvm's guest, which registers FEX itself";
      }
      {
        assertion = cfg.hostBinfmt -> crowdedMagics == { };
        message = "programs.steam-arm64.hostBinfmt: boot.binfmt.registrations holds ${
          lib.concatStringsSep "; " (
            lib.mapAttrsToList (
              name: magic:
              "${toString (lib.length (handlersOf magic))} handlers for ${name}'s ELF magic (${lib.concatStringsSep ", " (handlersOf magic)})"
            ) crowdedMagics
          )
        }; the kernel runs the first registered and the others never see a binary, so drop the other handler (an x86 entry in boot.binfmt.emulatedSystems, say) or hostBinfmt";
      }
      {
        assertion = cfg.gamescopeSession.enable -> config.programs.gamescope.enable;
        message = "programs.steam-arm64.gamescopeSession runs the gamescope programs.gamescope installs, and programs.gamescope.enable is false";
      }
      {
        assertion = cfg.x86.enable && fexOnHost -> cfg.hostBinfmt;
        message = "programs.steam-arm64.x86: on a 4K-page host, or with pageSwitch, the x86 client runs under the host's FEX and needs programs.steam-arm64.hostBinfmt for the binfmt handler and the FEX rootfs";
      }
    ];

    environment.systemPackages = [
      cfg.package
    ]
    ++ lib.optional cfg.x86.enable cfg.x86.package
    ++ lib.optional cfg.gamescopeSession.enable steam-arm64-gamescope;

    hardware.graphics.enable = lib.mkDefault true;
    hardware.steam-hardware.enable = lib.mkDefault true;

    programs.gamescope.enable = lib.mkDefault cfg.gamescopeSession.enable;
    services.displayManager.sessionPackages = lib.mkIf cfg.gamescopeSession.enable [
      gamescopeSessionFile
    ];

    boot.binfmt.registrations = lib.mkIf cfg.hostBinfmt (lib.mapAttrs (_: registration) elfMagics);

    fileSystems.${fexRootfs} = lib.mkIf cfg.hostBinfmt {
      device = "${pkgs.steam-x86-rootfs}";
      fsType = "erofs";
      options = [
        "loop"
        "ro"
        "nosuid"
        "nodev"
        "nofail"
      ];
    };

    environment.sessionVariables.FEX_ROOTFS = lib.mkIf cfg.hostBinfmt fexRootfs;

    networking.firewall = {
      allowedTCPPorts = openedPorts "tcp";
      allowedUDPPorts = openedPorts "udp";
      allowedUDPPortRanges = openedPorts "udpRanges";
    };
  };
}
