{
  lib,
  runCommand,
  glibc,
  glibcLocales,
  locales,
}:
let
  requested =
    if lib.elem "all" locales then
      ''sed -n 's,^\([^ ]*/[^ ]*\) \\$,\1,p' ${glibcLocales}/share/i18n/SUPPORTED | sort -u''
    else
      "printf '%s' ${lib.escapeShellArg (lib.concatLines locales)}";
in
runCommand "steam-arm64-guest-locales" { } ''
  ${requested} >entries
  root=$TMPDIR/root
  mkdir -p "$root${glibc}/lib/locale"
  while IFS=/ read -r name charmap; do
    input=$(sed 's/\([^.]*\)[^@]*\(.*\)/\1\2/' <<<"$name")
    ${glibc.bin}/bin/localedef --no-archive --prefix="$root" -i "$input" -f "$charmap" "$name"
  done <entries
  mv "$root${glibc}/lib/locale" "$out"
  while IFS=/ read -r name charmap; do
    loaded=$(LOCPATH=$out LC_ALL=$name ${glibc.bin}/bin/locale charmap 2>&1)
    if [ "$loaded" != "$charmap" ]; then
      echo "$name/$charmap: localedef wrote it, but glibc does not load it as $charmap through LOCPATH: $loaded"
      exit 1
    fi
  done <entries
''
