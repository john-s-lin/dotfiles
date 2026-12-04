#!/usr/bin/env bash
# Evaluate every flake output's drvPath across architectures in parallel (no builds).
# Usage: scripts/check-all.sh [jobs]
set -euo pipefail

if [ "$#" -gt 1 ]; then
    echo "Usage: $0 [jobs]" >&2
    exit 2
fi

jobs=${1:-}
if [ -z "$jobs" ]; then
    ncpu=$(nproc 2>/dev/null || sysctl -n hw.ncpu 2>/dev/null || echo 4)
    jobs=$(( ncpu < 6 ? ncpu : 6 ))
elif ! [[ "$jobs" =~ ^[1-9][0-9]*$ ]]; then
    echo "error: jobs must be a positive integer (got '$jobs')" >&2
    exit 2
fi

tmpdir=$(mktemp -d)
trap 'rm -rf "$tmpdir"' EXIT

targets=$(nix eval --impure --option warn-dirty false --raw --expr '
  let
    f = builtins.getFlake (toString ./.);
    sys = builtins.currentSystem;
    list = ns: attr:
      map (n: "${ns}\t${n}\t${attr}") (builtins.attrNames (f.${ns} or {}));
    listChecks =
      map (n: "checks.${sys}\t${n}\tdrvPath") (builtins.attrNames (f.checks.${sys} or {}));
  in builtins.concatStringsSep "\n" (
    list "nixosConfigurations" "config.system.build.toplevel.drvPath"
    ++ list "darwinConfigurations" "system.drvPath"
    ++ list "homeConfigurations" "activationPackage.drvPath"
    ++ listChecks
  )
')

rc=0
printf '%s\n' "$targets" | tr '\t\n' '\0\0' | xargs -0 -P "$jobs" -n 3 sh -c '
    tmpdir=$1 ns=$2 name=$3 attr=$4
    err="$tmpdir/$ns.$name.err"
    if nix eval --option warn-dirty false --raw ".#$ns.\"$name\".$attr" >/dev/null 2>"$err"; then
        rm -f "$err"
        printf "ok %s.%s\n" "$ns" "$name"
    else
        printf "FAIL %s.%s\n" "$ns" "$name" >&2
        exit 1
    fi
' _ "$tmpdir" || rc=$?

if [ "$rc" -ne 0 ]; then
    for err in "$tmpdir"/*.err; do
        [ -f "$err" ] || continue
        echo "--- $(basename "$err" .err) ---" >&2
        cat "$err" >&2
    done
    exit "$rc"
fi
