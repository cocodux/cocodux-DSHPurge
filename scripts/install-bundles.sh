#!/usr/bin/env bash
# Install the two sidebar bundles into a DSH profile.
#
#   bash scripts/install-bundles.sh                  # 从 bundles/ 里的 tgz 装（离线）
#   bash scripts/install-bundles.sh --profile tui
#   bash scripts/install-bundles.sh --dry-run
#   bash scripts/install-bundles.sh --source ../../dsh-system-monitor link   # 开发时链源码
#
# 两个插件是独立项目：
#   https://github.com/cocodux/dsh-system-monitor
#   https://github.com/cocodux/dsh-workspace-porter
# 本仓只带它们发布出来的 tgz（bundles/），源码在各自仓库。
#
# 装一个 bundle 需要两步，缺一不可：
#   1. 包进了 profile 的 node_modules        ← dsh plugin add
#   2. 包名在 profile 的 dsh.profile.bundles ← register-bundles.mjs
# 只做第一步，插件装好了但不会激活。
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUNDLES=(dsh-system-monitor dsh-workspace-porter)

PROFILE="${DSH_PROFILE:-web}"
DSH_HOME_DIR="${DSH_HOME:-$HOME/.dsh}"
SOURCE=""
DRY_RUN=0

usage() { sed -n '2,18p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit "${1:-0}"; }

while [[ $# -gt 0 ]]; do
  case "$1" in
    --profile) PROFILE="${2:?--profile needs a value}"; shift 2 ;;
    --home) DSH_HOME_DIR="${2:?--home needs a value}"; shift 2 ;;
    --source) SOURCE="${2:?--source needs a directory}"; shift 2 ;;
    --dry-run) DRY_RUN=1; shift ;;
    -h|--help) usage 0 ;;
    *) echo "unknown argument: $1" >&2; usage 2 ;;
  esac
done

run() {
  if [[ $DRY_RUN -eq 1 ]]; then printf 'dry-run: %s\n' "$*"; else "$@"; fi
}

PROFILE_DIR="$DSH_HOME_DIR/profiles/$PROFILE"
echo "profile: $PROFILE"
echo "profile dir: $PROFILE_DIR"

if [[ $DRY_RUN -eq 0 ]]; then
  command -v dsh  >/dev/null 2>&1 || { echo "dsh 不在 PATH 上：npm install -g @deepseek-ai/dsh" >&2; exit 1; }
  command -v pnpm >/dev/null 2>&1 || { echo "pnpm 不在 PATH 上：dsh plugin 转发给它，npm install -g pnpm" >&2; exit 1; }
fi

for name in "${BUNDLES[@]}"; do
  if [[ -n "$SOURCE" ]]; then
    # 开发模式：直接链一个源码目录
    run dsh plugin --profile "$PROFILE" add "link:$SOURCE"
    break
  fi
  tgz="$(ls "$REPO_ROOT/bundles/$name"-*.tgz 2>/dev/null | tail -1 || true)"
  if [[ -z "$tgz" ]]; then
    echo "缺少 $REPO_ROOT/bundles/$name-*.tgz" >&2
    echo "  · 从该插件仓库的 Release 下载，或" >&2
    echo "  · git clone 源码后：bash scripts/install-bundles.sh --source /path/to/$name" >&2
    exit 1
  fi
  echo "installing $name from $(basename "$tgz")"
  run dsh plugin --profile "$PROFILE" add "$tgz"
done

if [[ -n "$SOURCE" ]]; then
  run node "$REPO_ROOT/scripts/register-bundles.mjs" "$PROFILE_DIR" add "$(basename "$SOURCE")"
else
  run node "$REPO_ROOT/scripts/register-bundles.mjs" "$PROFILE_DIR" add "${BUNDLES[@]}"
fi

cat <<EOF

完成。重启 Harness 才会加载 Host 半：

  dsh --profile $PROFILE

重启后左侧栏出现 系统监控 / System monitor 与 工作区迁移 / Workspace porter。
卸载：bash scripts/uninstall-bundles.sh --profile $PROFILE
EOF
