#!/usr/bin/env bash
#
# Runs the tests of the serialization and of the save of models
# (src/Tests.hx) on the interpreter, on node and on cpp.
#
# Usage: tests/run.sh [interp] [js] [cpp] [completion]   (all four when none is given)
#
# `completion` types the tests the way an editor does for its completion,
# without running them: what the macros make in that mode has to be typed
# as well.
#
# golden/ holds saves written by earlier versions: they must load forever.
# A new one is written with: haxe build-interp.hxml -D write_reference
#
set -eu
cd "$(dirname "$0")"

TARGETS="${*:-interp js cpp completion}"
for target in $TARGETS; do
    echo "==> $target"
    case "$target" in
        interp) haxe build-interp.hxml ;;
        js) haxe build-js.hxml && node out/tests.js ;;
        cpp) haxe build-cpp.hxml > out/cpp-build.log 2>&1 || { tail -30 out/cpp-build.log; exit 1; }; ./out/cpp/Tests ;;
        completion) haxe build-interp.hxml -D completion -D no_inline --no-output ;;
        *) echo "unknown target: $target"; exit 1 ;;
    esac
done
echo "tracker tests: OK"
