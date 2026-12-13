#!/usr/bin/env bash
# 一次发布三个仓库：建仓（API）→ 推 main → 推 tags（SSH）。
#
#   GH_TOKEN=<token> bash scripts/publish-all.sh
#   GH_TOKEN=<token> bash scripts/publish-all.sh --public
#   GH_TOKEN=<token> bash scripts/publish-all.sh --dry-run
#
# 三个仓库：
#   cocodux/cocodux-DSHPurge      主体（迁移器 + purge 源码 + payload + 部署）
#   cocodux/dsh-system-monitor    侧栏插件：系统监控
#   cocodux/dsh-workspace-porter  侧栏插件：工作区迁移
#
# 建仓需要 API（token 要 `repo` 权限，或 fine-grained 的 Administration: write）；
# 推送走已配好的 SSH key，token 不写进 .git/config，也不留在磁盘上。
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OWNER="${DSH_OWNER:-cocodux}"
VISIBILITY="--public"
DRY_RUN=0
PUSH_ONLY=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --public) VISIBILITY="--public"; shift ;;
    --private) VISIBILITY="--private"; shift ;;
    --dry-run) DRY_RUN=1; shift ;;
    --push-only) PUSH_ONLY=1; shift ;;
    -h|--help) sed -n '2,18p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "unknown argument: $1" >&2; exit 2 ;;
  esac
done

PRIVATE=false
[[ "$VISIBILITY" == "--private" ]] && PRIVATE=true

TOKEN="${GH_TOKEN:-${GITHUB_TOKEN:-}}"
if [[ -z "$TOKEN" && $DRY_RUN -eq 0 && $PUSH_ONLY -eq 0 ]]; then
  cat >&2 <<'EOF'
需要 GH_TOKEN 才能建仓（推送本身走 SSH）：
  bash scripts/setup-github-auth.sh token
  GH_TOKEN=$(cat ~/.github-token) bash scripts/publish-all.sh --public
EOF
  exit 2
fi

api() {
  local method="$1" path="$2" body="${3:-}"
  if [[ -n "$body" ]]; then
    curl -sS -X "$method" \
      -H "authorization: Bearer $TOKEN" \
      -H "accept: application/vnd.github+json" \
      -H "x-github-api-version: 2022-11-28" \
      -H "content-type: application/json" \
      -d "$body" "https://api.github.com$path"
  else
    curl -sS -X "$method" \
      -H "authorization: Bearer $TOKEN" \
      -H "accept: application/vnd.github+json" \
      -H "x-github-api-version: 2022-11-28" \
      "https://api.github.com$path"
  fi
}

field() {
  node -e 'let s="";process.stdin.on("data",d=>s+=d).on("end",()=>{try{const j=JSON.parse(s);const v=process.argv[1].split(".").reduce((a,k)=>a?.[k],j);if(v!==undefined)console.log(v)}catch{}})' "$1"
}

if [[ $DRY_RUN -eq 0 ]]; then
  ME="$(api GET /user)"
  LOGIN="$(printf '%s' "$ME" | field login)"
  if [[ -z "$LOGIN" ]]; then
    echo "token 无效：$(printf '%s' "$ME" | field message)" >&2
    exit 1
  fi
  echo "authenticated as $LOGIN"
  if [[ "$LOGIN" != "$OWNER" ]]; then
    echo "注意：token 属于 $LOGIN，仓库将建在 $LOGIN 名下；用 DSH_OWNER=$LOGIN 覆盖目标命名空间"
    OWNER="$LOGIN"
  fi
fi

publish() {
  local dir="$1" name="$2" description="$3"
  echo
  echo "=== $OWNER/$name ==="

  if [[ ! -d "$dir/.git" ]]; then
    echo "跳过：$dir 不是 git 仓库" >&2
    return 1
  fi

  local existing created
  if [[ $PUSH_ONLY -eq 1 ]]; then
    echo "push-only：跳过建仓"
  elif [[ $DRY_RUN -eq 1 ]]; then
    echo "dry-run: POST /user/repos {name: $name, private: $PRIVATE}"
  else
    existing="$(api GET "/repos/$OWNER/$name")"
    if [[ -n "$(printf '%s' "$existing" | field full_name)" ]]; then
      echo "仓库已存在"
    else
      created="$(api POST /user/repos "{\"name\":\"$name\",\"private\":$PRIVATE,\"description\":\"$description\"}")"
      if [[ -z "$(printf '%s' "$created" | field full_name)" ]]; then
        echo "建仓失败：$(printf '%s' "$created" | field message)" >&2
        return 1
      fi
      echo "已建仓"
    fi
  fi

  git -C "$dir" remote remove origin >/dev/null 2>&1 || true
  git -C "$dir" remote add origin "git@github.com:$OWNER/$name.git"

  local branch
  branch="$(git -C "$dir" rev-parse --abbrev-ref HEAD)"
  if [[ $DRY_RUN -eq 1 ]]; then
    echo "dry-run: git -C $dir push origin $branch --tags"
    return 0
  fi

  git -C "$dir" push -u origin "$branch" --tags
  echo "pushed $branch + $(git -C "$dir" tag -l | tr '\n' ' ')"
  echo "https://github.com/$OWNER/$name"
}

fail=0
publish "$REPO_ROOT" "cocodux-DSHPurge" \
  "DeepSeek Harness on Ubuntu/Linux: DSH + dsh-purge host patches + config + the two sidebar bundles, deployable in one command" || fail=$((fail + 1))
publish "${DSH_MONITOR_DIR:-$HOME/dsh-system-monitor}" "cocodux-DSHPurge-system-monitor-plugin" \
  "Left-sidebar system monitor bundle for DeepSeek Harness: CPU, memory and storage gauges with history, per-core bars, volumes and top processes" || fail=$((fail + 1))
publish "${DSH_PORTER_DIR:-$HOME/dsh-workspace-porter}" "cocodux-DSHPurge-workspace-porter-plugin" \
  "Import and export whole DeepSeek Harness workspaces with their memory: session logs, attachments, schedules and optional project files" || fail=$((fail + 1))

echo
if [[ $fail -eq 0 ]]; then
  echo "三个仓库都已发布。"
  echo "主体的 tag v1.3.0 会触发 release 流水线，把 cocodux-dshpurge-1.3.0.tar.gz、"
  echo "两个插件 tgz 与 SHA256SUMS 挂到 Release；两个插件的 v1.0.0 同样。"
else
  echo "有 $fail 个仓库没发出去，看上面的输出。" >&2
  exit 1
fi
