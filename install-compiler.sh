#!/usr/bin/env bash
set -eo pipefail
mkdir -p "$KATA_OUT/bin"
tar -xzf "$KATA_ARCHIVE" -C "$KATA_OUT/bin"
