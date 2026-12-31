{
  lib,
  testers,
  writeShellScript,
}:

rec {
  # These fixtures require a case-sensitive build filesystem.
  zipTree = {
    populate = ''
      mkdir -p Docs docs elsewhere
      touch 'Docs/Guide File' 'docs/guide file' 'elsewhere/GUIDE FILE' 'ÉTÉ' 'été'
    '';
    hash = "sha256-HMyw/QgUJhsiW9db0fR3Id+nAWI7klUwE3bj0sAA+Zo=";
    conflicts = [
      [
        "Docs"
        "docs"
      ]
      [
        "Docs/Guide File"
        "docs/guide file"
      ]
      [
        "ÉTÉ"
        "été"
      ]
    ];
  };

  tree = {
    populate = zipTree.populate + ''
      touch $'line\nBREAK' $'Line\nbreak'
      touch 0 00 01 1 README Readme readme
    '';
    hash = "sha256-xfVlpfRCmksk+Tq3QCm9EU52ShGPmGGToAtpPNiOn74=";
    conflicts = zipTree.conflicts ++ [
      [
        "line\nBREAK"
        "Line\nbreak"
      ]
      [
        "README"
        "Readme"
      ]
      [
        "README"
        "readme"
      ]
    ];
  };

  expectWarnings =
    {
      paths,
      skipped ? false,
    }:
    fetcher:
    let
      count = toString (builtins.length paths);
    in
    testers.invalidateFetcherByDrvHash (
      args:
      (fetcher args).overrideAttrs (previousAttrs: {
        builder = writeShellScript "assert-case-conflict-warnings" ''
          (source ${previousAttrs.builder}) 2>&1 | tee fetch.log
          count=$(grep -c '^warning: paths .* differ only by case$' fetch.log || true)
          if [[ "$count" != ${count} ]]; then
            echo "Expected ${count} case-conflict warnings, got $count" >&2
            exit 1
          fi
          count=$(grep -c '^hint: These paths can collide on case-insensitive filesystems' fetch.log || true)
          if [[ "$count" != ${if paths == [ ] then "0" else "1"} ]]; then
            echo "Expected ${if paths == [ ] then "zero" else "one"} case-conflict hints, got $count" >&2
            exit 1
          fi
          count=$(grep -Fxc 'warning: skipping case conflict check because Unicode lowercasing is unavailable' fetch.log || true)
          if [[ "$count" != ${if skipped then "1" else "0"} ]]; then
            echo "Expected ${if skipped then "one" else "zero"} skipped-check warnings, got $count" >&2
            exit 1
          fi
          ${lib.optionalString (paths != [ ]) ''
            checkWarning() {
              local first second
              printf -v first '%q' "$1"
              printf -v second '%q' "$2"
              grep -Fxq \
                -e "warning: paths $first and $second differ only by case" \
                -e "warning: paths $second and $first differ only by case" fetch.log
            }
            ${lib.concatMapStringsSep "\n" (pair: "checkWarning ${lib.escapeShellArgs pair}") paths}
          ''}
        '';
      })
    );
}
