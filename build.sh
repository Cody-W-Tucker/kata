#!/usr/bin/env bash
set -eo pipefail
export HOME="$TMPDIR"
blood lint
blood test
mkdir -p "$KATA_OUT/bin" "$KATA_OUT/libexec" "$KATA_OUT/share/kata"
cp -r skills/kata/. "$KATA_OUT/share/kata/"
blood build --offline -o "$KATA_OUT/libexec/kata"
makeWrapper "$KATA_OUT/libexec/kata" "$KATA_OUT/bin/kata" \
  --prefix PATH : "$KATA_RUNTIME_PATH" \
  --set KATA_GUIDES "$KATA_OUT/share/kata" \
  --set KATA_LEGACY_BASH "$KATA_LEGACY_BASH"
