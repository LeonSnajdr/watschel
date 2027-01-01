#!/bin/sh
# Runs the logic tests without a Mac.
MSYS_NO_PATHCONV=1 docker run --rm -v "$(pwd -W 2>/dev/null || pwd):/src" -v watschel-build:/build -w /src swift:latest \
    swift test --scratch-path /build "$@"
