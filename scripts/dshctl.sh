#!/usr/bin/env bash
# DSH 运维入口：dshctl status|start|stop|restart|logs|token|verify|watchdog|ws|access
# 环境变量：DSH_HOME / DSH_PREFIX / DSH_PORT / DSH_PUBLIC_URL / DSH_TRUSTED_HOST
set -uo pipefail

DSH_HOME="${DSH_HOME:-$HOME/dsh-home}"
# 公网参数持久化（install.sh 或 nginx-dsh.sh 会写）
[ -f "$DSH_HOME/.dsh-web-env" ] && . "$DSH_HOME/.dsh-web-env"
DSH_PREFIX="${DSH_PREFIX:-$HOME/.local}"
DSH_PORT="${DSH_PORT:-3080}"
DSH_BIND="${DSH_BIND:-127.0.0.1}"
DSH_PUBLIC_URL="${DSH_PUBLIC_URL:-}"
DSH_TRUSTED_HOST="${DSH_TRUSTED_HOST:-}"
LAUNCHER="${DSH_LAUNCHER:-$HOME/cocodux-DSHPurge/bin/dsh.sh}"
[ -f "$LAUNCHER" ] || LAUNCHER="$HOME/dsh-ubuntu-migrate/bin/dsh.sh"
WATCHDOG="${DSH_WATCHDOG:-$HOME/dsh-watchdog.sh}"
WS_TOOL="${DSH_WS_TOOL:-$HOME/cocodux-DSHPurge/scripts/workspace.sh}"
[ -f "$WS_TOOL" ] || WS_TOOL="$HOME/dsh-ubuntu-migrate/scripts/workspace.sh"
# 本仓库（迁移器）自己的位置：脚本所在目录的上一级，否则按安装约定找
SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
REPO_DIR="${DSH_REPO_DIR:-}"
if [ -z "$REPO_DIR" ]; then
  if [ -f "$SELF_DIR/../install.sh" ]; then REPO_DIR="$(cd "$SELF_DIR/.." && pwd -P)"
  elif [ -f "$HOME/cocodux-DSHPurge/install.sh" ]; then REPO_DIR="$HOME/cocodux-DSHPurge"
  elif [ -f "$HOME/dsh-ubuntu-migrate/install.sh" ]; then REPO_DIR="$HOME/dsh-ubuntu-migrate"
  else REPO_DIR=""
  fi
fi
INSTALLER_REPO="cocodux/cocodux-DSHPurge"
PROFILE_DIR="$DSH_HOME/profiles/${DSH_PROFILE:-web}"

DSH_BIN="$DSH_PREFIX/bin/dsh"
export DSH_HOME
export PATH="$DSH_PREFIX/node/bin:$DSH_PREFIX/bin:$PATH"

running() { ss -ltn 2>/dev/null | grep -q "$DSH_BIND:$DSH_PORT"; }

start() {
  if running; then echo "已在运行（端口 $DSH_PORT）"; return 0; fi
  args=(--no-open --host "$DSH_BIND" --port "$DSH_PORT")
  [ -n "$DSH_PUBLIC_URL" ] && args+=(--public-url "$DSH_PUBLIC_URL")
  [ -n "$DSH_TRUSTED_HOST" ] && args+=(--trusted-host "$DSH_TRUSTED_HOST")
  mkdir -p "$DSH_HOME/logs"
  chmod +x "$LAUNCHER" 2>/dev/null || true
  cd "$HOME"
  if [ -x "$LAUNCHER" ]; then
    nohup setsid "$LAUNCHER" "${args[@]}" >> "$DSH_HOME/logs/service.log" 2>&1 &
  else
    nohup setsid bash "$LAUNCHER" "${args[@]}" >> "$DSH_HOME/logs/service.log" 2>&1 &
  fi
  for _ in $(seq 1 20); do sleep 1; running && { echo "已启动"; return 0; }; done
  echo "启动超时，看日志：dshctl logs 80" >&2; return 1
}

stop() {
  pkill -f "dsh/lib/bin.js.*--port $DSH_PORT" 2>/dev/null || true
  pkill -f "dsh web .*--port $DSH_PORT" 2>/dev/null || true
  sleep 1
  running && echo "仍在运行（可能被看门狗拉起；先停 cron）" || echo "已停止"
}

# ── 迁移器自身的版本与更新 ─────────────────────────────────────────────────
installer_version() {
  local dir="$REPO_DIR"
  [ -n "$dir" ] || { echo "unknown"; return 0; }
  if [ -d "$dir/.git" ]; then
    git -C "$dir" describe --tags --always --dirty 2>/dev/null && return 0
  fi
  node -p "require('$dir/package.json').version" 2>/dev/null || echo "unknown"
}

pkg_version() {
  node -p "require('$1/package.json').version" 2>/dev/null || echo "—"
}

cmd_version() {
  echo "== 迁移器 =="
  echo "版本      $(installer_version)"
  echo "目录      ${REPO_DIR:-未找到（设置 DSH_REPO_DIR）}"
  if [ -n "$REPO_DIR" ] && [ -d "$REPO_DIR/.git" ]; then
    echo "提交      $(git -C "$REPO_DIR" log -1 --format='%h %s（%cr）' 2>/dev/null)"
    echo "远端      $(git -C "$REPO_DIR" remote get-url origin 2>/dev/null || echo '—')"
  fi
  echo
  echo "== 运行时 =="
  echo "dsh       $("$DSH_BIN" --version 2>/dev/null || echo '未安装')"
  echo "node      $(node -v 2>/dev/null || echo '—')"
  echo "pnpm      $(pnpm -v 2>/dev/null || echo '—')"
  echo "purge     $(pkg_version "$PROFILE_DIR/node_modules/dsh-purge-community")"
  echo "qwen      $(pkg_version "$PROFILE_DIR/node_modules/dsh-qwen-studio")"
  echo "监控      $(pkg_version "$PROFILE_DIR/node_modules/dsh-system-monitor")"
  echo "迁移      $(pkg_version "$PROFILE_DIR/node_modules/dsh-workspace-porter")"
  echo
  echo "== 服务 =="
  if running; then echo "运行中    $DSH_BIND:$DSH_PORT"; else echo "未运行"; fi
  echo "profile   ${DSH_PROFILE:-web}（$PROFILE_DIR）"
}

# 最新发行 tag：先问 GitHub API，失败退回 git ls-remote（都不需要 token）
latest_release_tag() {
  local tag
  tag="$(curl -fsS --max-time 8 -H 'accept: application/vnd.github+json' \
          "https://api.github.com/repos/$INSTALLER_REPO/releases/latest" 2>/dev/null \
        | sed -n 's/.*"tag_name": *"\([^"]*\)".*/\1/p' | head -1)"
  if [ -n "$tag" ]; then echo "$tag"; return 0; fi
  [ -n "$REPO_DIR" ] && git -C "$REPO_DIR" ls-remote --tags --refs origin 2>/dev/null \
    | sed 's|.*refs/tags/||' | grep -E '^v?[0-9]+\.[0-9]+' | sort -V | tail -1
}

# 没有 git 检出（例如用 tar.gz 安装包部署）时的更新方式：
# 下载发行版源码包 → 校验 SHA256SUMS → 解压到独立目录，不覆盖现有安装。
fetch_release_tarball() {
  local tag version base tmp tarball sums
  tag="$(latest_release_tag)"
  if [ -z "$tag" ]; then
    echo "查不到最新发行版：网络不可达，或仓库还没有 Release。" >&2
    echo "手动：从 https://github.com/$INSTALLER_REPO/releases 下载源码包，解压后跑 install.sh --skip-daemon --skip-access" >&2
    return 1
  fi
  version="${tag#v}"
  base="https://github.com/$INSTALLER_REPO/releases/download/$tag"
  tmp="$(mktemp -d)"
  tarball="$tmp/cocodux-dshpurge-$version.tar.gz"

  echo "最新版本  $tag"
  echo "下载      $base/cocodux-dshpurge-$version.tar.gz"
  if ! curl -fsSL --max-time 300 -o "$tarball" "$base/cocodux-dshpurge-$version.tar.gz"; then
    rm -rf "$tmp"; echo "下载失败" >&2; return 1
  fi

  if curl -fsSL --max-time 30 -o "$tmp/SHA256SUMS" "$base/SHA256SUMS" 2>/dev/null; then
    sums="$(grep -E "cocodux-dshpurge-$version\.tar\.gz$" "$tmp/SHA256SUMS" || true)"
    if [ -n "$sums" ]; then
      ( cd "$tmp" && printf '%s\n' "$sums" | sha256sum -c - >/dev/null 2>&1 ) \
        && echo "校验      SHA256 通过" \
        || { rm -rf "$tmp"; echo "SHA256 校验失败，已放弃" >&2; return 1; }
    else
      echo "校验      发行版没有对应校验和，跳过"
    fi
  else
    echo "校验      取不到 SHA256SUMS，跳过"
  fi

  local dest="$HOME/.cache/cocodux-dshpurge/$version"
  mkdir -p "$(dirname "$dest")"
  rm -rf "$dest"
  tar -xzf "$tarball" -C "$tmp"
  local root
  root="$(find "$tmp" -maxdepth 1 -mindepth 1 -type d ! -name '.*' | head -1)"
  [ -n "$root" ] || { rm -rf "$tmp"; echo "解压后没有目录" >&2; return 1; }
  mv "$root" "$dest"
  rm -rf "$tmp"

  mkdir -p "$DSH_HOME/logs"
  printf '%s release %s -> %s\n' "$(date -Is)" "$(installer_version)" "$dest" >> "$DSH_HOME/logs/updates.log"

  echo "已解压到  $dest"
  echo
  echo "现有安装在 ${REPO_DIR:-未知} 保持不变。要用新版本："
  echo "  DSH_REPO_DIR=$dest bash $dest/install.sh --skip-daemon --skip-access"
  echo "  dshctl restart"
  echo "（--skip-daemon 不动 cron；确认无误后再跑一次不带 --skip-daemon 的 install.sh 即可接管守护）"
}

cmd_update() {
  local apply=0 from_release=0
  case "${1:-}" in
    --check) ;;
    --apply) apply=1 ;;
    --from-release) from_release=1 ;;
    "") apply=1 ;;
    *) echo "用法：dshctl update [--check|--apply|--from-release]" >&2; return 2 ;;
  esac

  if [ "$from_release" -eq 1 ]; then
    fetch_release_tarball
    return $?
  fi

  if [ -z "$REPO_DIR" ] || [ ! -d "$REPO_DIR/.git" ]; then
    echo "这不是 git 检出，无法用 git 拉取。用发行包方式更新：" >&2
    echo "  dshctl update --from-release" >&2
    return 1
  fi

  local current latest dirty
  current="$(git -C "$REPO_DIR" describe --tags --always 2>/dev/null)"
  echo "当前版本  $current"
  echo "远端      $(git -C "$REPO_DIR" remote get-url origin 2>/dev/null)"

  echo "检查最新发行版（$INSTALLER_REPO）…"
  latest="$(latest_release_tag)"
  if [ -z "$latest" ]; then
    echo "查不到最新发行版：网络不可达，或仓库还没有 Release。手动拉取：git -C $REPO_DIR pull --ff-only" >&2
    return 1
  fi
  echo "最新版本  $latest"

  if [ "$(git -C "$REPO_DIR" describe --tags --abbrev=0 2>/dev/null)" = "$latest" ]; then
    echo "已是最新版本，无需更新。"
    return 0
  fi

  echo
  echo "将要拉取的提交："
  git -C "$REPO_DIR" log --oneline "HEAD..$latest" 2>/dev/null | head -20 || echo "  （本地没有这个 tag，先 fetch）"

  if [ "$apply" -eq 0 ]; then
    echo
    echo "只检查，未改动。要更新：dshctl update --apply"
    return 0
  fi

  dirty="$(git -C "$REPO_DIR" status --porcelain | head -5)"
  if [ -n "$dirty" ]; then
    echo "工作区有未提交改动，先处理再更新：" >&2
    printf '%s\n' "$dirty" >&2
    return 1
  fi

  echo
  echo "拉取…"
  git -C "$REPO_DIR" fetch --tags origin || { echo "fetch 失败" >&2; return 1; }
  git -C "$REPO_DIR" merge --ff-only "$latest" || { echo "快进合并失败（本地有分叉提交）" >&2; return 1; }

  mkdir -p "$DSH_HOME/logs"
  printf '%s %s -> %s\n' "$(date -Is)" "$current" "$latest" >> "$DSH_HOME/logs/updates.log"

  echo "已更新到 $latest"
  echo
  echo "配置与插件可能也变了，重新铺一遍（不动守护）："
  echo "  bash $REPO_DIR/install.sh --skip-daemon --skip-access"
  echo "然后重启服务：dshctl restart"
}

case "${1:-status}" in
  status)
    running && echo "运行中（$DSH_BIND:$DSH_PORT）" || echo "未运行"
    pgrep -af 'dsh/lib/bin.js' | grep -v grep | head -3 || true
    ;;
  start) start ;;
  stop) stop ;;
  restart) stop; sleep 1; start ;;
  logs) tail -n "${2:-40}" "$DSH_HOME/logs/service.log" ;;
  token)
    # --fresh 追加一个时间戳：URL 变了，浏览器就不会拿着旧页面（旧模块 rev）不放。
    # 重启或更新后，旧页面的 rev 已经被服务端丢弃，硬刷新不了时用这个地址。
    _url="$(grep -oE "http://[0-9a-zA-Z.-]+(:[0-9]+)?/\?token=[A-Za-z0-9_-]*" "$DSH_HOME/logs/service.log" | tail -1)"
    if [ "${2:-}" = "--fresh" ] && [ -n "$_url" ]; then
      case "$_url" in *\?*) _url="$_url&_=$(date +%s)" ;; *) _url="$_url?_=$(date +%s)" ;; esac
    fi
    [ -n "$_url" ] && echo "$_url"
    [ "${2:-}" = "--fresh" ] && echo "（带时间戳，保证绕过浏览器缓存与旧模块引用）"
    [ -n "$DSH_PUBLIC_URL" ] && echo "（首次访问用上面地址；之后直接开 ${DSH_PUBLIC_URL}）"
    ;;
  version|--version|-V) cmd_version ;;
  update)
    shift || true
    cmd_update "${1:-}"
    ;;
  verify) bash "${DSH_VERIFY:-$HOME/cocodux-DSHPurge/scripts/verify.sh}" 2>&1 | tail -20 ;;
  watchdog) tail -n 20 "$DSH_HOME/logs/watchdog.log" 2>/dev/null || echo "无记录" ;;
  access)
    shift || true
    ACC="${DSH_ACCESS:-$HOME/cocodux-DSHPurge/scripts/access.sh}"
    [ -f "$ACC" ] || ACC="$(cd "$(dirname "$0")" && pwd -P)/access.sh"
    [ -f "$ACC" ] || { echo "找不到 access.sh（设置 DSH_ACCESS 或回到仓库目录）" >&2; exit 1; }
    exec bash "$ACC" "$@"
    ;;
  ws|workspace)
    shift || true
    [ -f "$WS_TOOL" ] || WS_TOOL="$(cd "$(dirname "$0")" && pwd -P)/workspace.sh"
    [ -f "$WS_TOOL" ] || { echo "找不到 $WS_TOOL（设置 DSH_WS_TOOL 或回到仓库目录执行）" >&2; exit 1; }
    exec bash "$WS_TOOL" "$@"
    ;;
  *) cat <<'EOF'
用法：dshctl {status|start|stop|restart|logs [n]|token [--fresh]|version|update|verify|watchdog|ws <子命令>}

  token --fresh                    带时间戳的访问地址：重启后用它能绕过旧页面缓存

  version                          迁移器版本、运行时与已装插件版本、服务状态
  update --check                   只查最新发行版，不改动
  update [--apply]                 拉取最新发行版（要求工作区干净），并提示重新铺配置
  update --from-release            没有 git 检出时：下载发行包、校验 SHA256、解压到新目录

  access show|apply|doctor|rollback   访问模式（跳板/网关/WG，见 docs/ACCESS.md）
  ws list [-v]                     列出工作区
  ws export [--all|--workspace SEL] [-o DIR] [--with-files] [--with-cache]
  ws inspect ARCHIVE [--verify]
  ws import ARCHIVE [--target PATH] [--map OLD=NEW] [--restore-files] [--force]
EOF
     ;;
esac