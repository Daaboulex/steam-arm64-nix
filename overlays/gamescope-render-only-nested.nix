{
  meta = {
    reason = "gamescope refuses a GPU with no DRM primary node even when it runs nested or headless, so on Asahi, where Apple's GPU and display controller are separate devices, it finds no GPU; the upstream change keeps that check for the session backends alone";
    added = "2026-12-04";
    upstream = "https://github.com/ValveSoftware/gamescope/pull/2365";
    owns = [ "gamescope-render-only-nested.patch" ];
  };
  dropWhenBuilds =
    pkgs:
    (builtins.getFlake (toString ../.)).inputs.std.lib.sourceContainsPatch {
      inherit pkgs;
      inherit (pkgs.gamescope) src;
      patch = ../gamescope-render-only-nested.patch;
    };
  overlay = _final: prev: {
    gamescope = prev.gamescope.overrideAttrs (o: {
      patches = (o.patches or [ ]) ++ [ ../gamescope-render-only-nested.patch ];
    });
  };
}
