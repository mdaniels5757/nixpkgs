#!/usr/bin/env bash

set -o pipefail

# Nixpkgs glibc and musl have C.UTF-8 built in.
# Darwin stdenv has en_US.UTF-8.
# We'll warn if a "weird" libc has neither.
utf8Locale=C.UTF-8
if [[ "$OSTYPE" == darwin* ]]; then
    utf8Locale=en_US.UTF-8
fi

if ! find "$1" -mindepth 1 -printf '%P\0' |
    # Input format: "path\0"
    # Output format: "${lowercase(path)}//${path}\0"
    LC_ALL="$utf8Locale" awk '
        BEGIN {
            RS = ORS = "\0"
            # Ensure lowercase conversion works as expected for the UTF-8 encodings
            # of É and é and the ASCII encoding of I.
            unicodeLower = length("\303\211") == 1 &&
                tolower("\303\211") == "\303\251" && tolower("I") == "i"
            if (!unicodeLower) {
                printf "warning: skipping case conflict check because Unicode lowercasing is unavailable\n" > "/dev/stderr"
            }
        }
        # We need to read the input even when the check is skipped so find can finish.
        # "//" is a valid sentinel because relative paths from find cannot contain two consecutive slashes.
        unicodeLower { print tolower($0) "//" $0 }
    ' |
    # Sort by lowercase path to make conflicts adjacent
    LC_ALL=C sort -z --parallel=1 -S 4M |
    # For each group with the same lowercase path, pair the first original path
    # with each subsequent one.
    # Example: "README", "Readme" and "readme" produce "README\0Readme\0README\0readme\0".
    LC_ALL=C awk '
        BEGIN { RS = ORS = "\0"; FS = "//" }
        NR > 1 && $1 == previous {
            print first
            print $2
            next
        }
        {
            # Force string comparison for numeric filenames like 1 and 01.
            previous = $1 ""
            first = $2
        }
    ' |
    {
        foundConflict=
        while IFS= read -r -d '' first && IFS= read -r -d '' second; do
            printf 'warning: paths %q and %q differ only by case\n' "$first" "$second" >&2
            foundConflict=1
        done
        if [[ -n "$foundConflict" ]]; then
            printf 'hint: %s %s\n' \
                'These paths can collide on case-insensitive filesystems, including on Darwin.' \
                'Consider deleting or renaming one path in each pair upstream or in postFetch.' >&2
        fi
    }; then
    printf 'warning: could not check for case-insensitive path conflicts\n' >&2
fi
