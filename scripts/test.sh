#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "${repo_dir}/scripts/xcode-env.sh"
# Local checks and releases still run both stages in order.
case "${1:-all}" in
    all|tests|bundle) ;;
    *) echo "Usage: $0 [all|tests|bundle]" >&2; exit 2 ;;
esac

if [[ "${1:-all}" != bundle ]]; then
    swift test ${SIMPLEMACFIXES_CI_LOCKED:+--force-resolved-versions} --package-path "${repo_dir}"
fi
if [[ "${1:-all}" != tests ]]; then
    "${repo_dir}/scripts/build-app.sh"
    codesign --verify --deep --strict "${repo_dir}/build/Simple Mac Fixes Dev.app"
    plutil -lint "${repo_dir}/build/Simple Mac Fixes Dev.app/Contents/Info.plist"
fi
