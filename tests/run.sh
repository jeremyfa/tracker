#!/usr/bin/env bash
#
# Runs the tests of the serialization and of the save of models
# (src/Tests.hx) on the interpreter, on node and on cpp.
#
# Usage: tests/run.sh [interp] [js] [cpp]   (all three when none is given)
#
# golden/ holds saves written by earlier versions: they must load forever.
# A new one is written with: haxe build-interp.hxml -D write_reference
#
set -eu
cd "$(dirname "$0")"

TARGETS="${*:-interp js cpp}"
for target in $TARGETS; do
    echo "==> $target"
    case "$target" in
        interp) haxe build-interp.hxml ;;
        js) haxe build-js.hxml && node out/tests.js ;;
        cpp) haxe build-cpp.hxml > out/cpp-build.log 2>&1 || { tail -30 out/cpp-build.log; exit 1; }; ./out/cpp/Tests ;;
        *) echo "unknown target: $target"; exit 1 ;;
    esac
done
echo "tracker tests: OK"
