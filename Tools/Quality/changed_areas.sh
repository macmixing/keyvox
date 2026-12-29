#!/usr/bin/env bash
# Reads changed file paths, one a line, and prints which test suites they can affect as
# `<suite>=true|false` lines. A path it does not recognize affects every suite.
set -euo pipefail

ios=false
mac=false
packages=false
pronunciation=false

mark_areas() {
  case "$1" in
    # Markdown the packages bundle.
    Packages/*/Sources/*.md | Packages/*/Tests/*.md) ;;
    *.md) return 0 ;;
    # A package's own version, read by no build or test.
    Packages/*/*/VERSION) ;;
    Packages/*/VERSION) return 0 ;;
  esac

  case "$1" in
    iOS/*) ios=true ;;
    macOS/*) mac=true ;;
    Packages/KeyVoxLinguistics/*) ios=true mac=true packages=true pronunciation=true ;;
    Packages/*) ios=true mac=true packages=true ;;
    # Bundled by both apps.
    Tools/Models/*) ios=true mac=true ;;
    Tools/Pronunciation/*) pronunciation=true ;;
    Tools/Quality/*) ios=true mac=true packages=true pronunciation=true ;;
    # Built and run on their own, by no suite here.
    Tools/* | Android/* | ModelTraining/* | Native/*) ;;
    .github/FUNDING.yml | .github/ISSUE_TEMPLATE/*) ;;
    *) ios=true mac=true packages=true pronunciation=true ;;
  esac
}

while IFS= read -r path || [[ -n "$path" ]]; do
  [[ -z "$path" ]] || mark_areas "$path"
done

echo "ios=$ios"
echo "mac=$mac"
echo "packages=$packages"
echo "pronunciation=$pronunciation"
