#!/bin/bash
set -euo pipefail

if [[ $# -ne 1 ]]; then
  printf 'Usage: %s <Info.plist | --validate>\n' "$0" >&2
  exit 1
fi

VERSION_PATTERN='^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$'
BUILD_PATTERN='^[0-9]+(\.[0-9]+){0,2}$'

if [[ -n "${APP_VERSION:-}" || "$1" == --validate ]]; then
  if [[ ! "${APP_VERSION:-}" =~ $VERSION_PATTERN ]]; then
    printf 'Version must be three numbers, such as 1.2.3 (without a v prefix).\n' >&2
    exit 1
  fi
fi
if [[ -n "${BUILD_NUMBER:-}" && ! "$BUILD_NUMBER" =~ $BUILD_PATTERN ]]; then
  printf 'BUILD_NUMBER must contain one to three numeric components.\n' >&2
  exit 1
fi

# The release workflow also uses validation on Linux, where PlistBuddy is unavailable.
if [[ "$1" == --validate ]]; then
  exit 0
fi

if [[ ! -f "$1" ]]; then
  printf 'Info.plist not found: %s\n' "$1" >&2
  exit 1
fi
if [[ -n "${APP_VERSION:-}" ]]; then
  /usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $APP_VERSION" "$1"
fi
if [[ -n "${BUILD_NUMBER:-}" ]]; then
  /usr/libexec/PlistBuddy -c "Set :CFBundleVersion $BUILD_NUMBER" "$1"
fi
