#!/usr/bin/env bash
# Remove the two sidebar bundles from a DSH profile.
#
#   bash scripts/uninstall-bundles.sh
#   bash scripts/uninstall-bundles.sh --profile tui --dry-run
#
# 只动包与 bundle 登记，不碰会话、工作区、附件和 profile 设置。
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUNDLES=(dsh-system-monitor dsh-workspace-porter)
PROFILE="${DSH_PROFILE:-web}"
DSH_HOME_DIR="${DSH_HOME:-$HOME/.dsh}"
DRY_RUN=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --profile) PROFILE="${2:?--profile needs a value}"; shift 2 ;;
    --home) DSH_HOME_DIR="${2:?--home needs a value}"; shift 2 ;;
    --dry-run) DRY_RUN=1; shift ;;
    -h|--help) sed -n '2,8p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "unknown argument: $1" >&2; exit 2 ;;
  esac
done

PROFILE_DIR="$DSH_HOME_DIR/profiles/$PROFILE"
run() { if [[ $DRY_RUN -eq 1 ]]; then printf 'dry-run: %s\n' "$*"; else "$@"; fi; }

echo "profile: $PROFILE"
run node "$REPO_ROOT/scripts/register-bundles.mjs" "$PROFILE_DIR" remove "${BUNDLES[@]}"

if command -v pnpm >/dev/null 2>&1; then
  for name in "${BUNDLES[@]}"; do
    run dsh plugin --profile "$PROFILE" remove "$name"
  done
else
  echo "pnpm 不在 PATH 上：跳过包移除；bundle 已从启动栈注销，不会再加载" >&2
fi

echo "完成。重启 Harness 以卸载已加载的模块。"
