#!/usr/bin/env bash
# 仓库静态校验（推送 / 发版前跑这一条）：
#
#   1. 每个 shell 脚本语法过 `bash -n`，每个 .mjs 过 `node --check`
#   2. 隐私扫描：凭据形态串、PEM 私钥头、个人绝对路径、会话与身份标记
#      （行内可写 `dsh-verify: allow` 标注「这是正则或忽略规则，不是本机数据」）
#   3. vendor/ 下两版 purge 源码完整（补丁模板数、锚点、bin 入口、LICENSE）
#   4. bundles/ 下两个插件的 tgz 完整（index.js / client.js / package.json / locale）
#   5. 离线插件 tgz（purge / qwen-studio / yaml）在位
#   6. payload 全套在位（注入层、两套预设、23 个红队技能、qwen 状态）
#
# 运行期验收（装完之后体检）是另一个脚本：scripts/verify.sh
#
#   bash scripts/verify-repo.sh
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO_ROOT"

fail=0
ok()  { printf 'ok   %s\n' "$*"; }
bad() { printf 'FAIL %s\n' "$*"; fail=$((fail + 1)); }

# ---- 1. syntax --------------------------------------------------------------
mapfile -t SH_FILES < <(git ls-files --cached --others --exclude-standard '*.sh' 2>/dev/null | head -200)
for file in "${SH_FILES[@]}"; do
  [[ -f "$file" ]] || continue
  if bash -n "$file" >/dev/null 2>&1; then ok "sh  $file"; else bad "sh  $file"; bash -n "$file" || true; fi
done

mapfile -t MJS_FILES < <(git ls-files --cached --others --exclude-standard '*.mjs' 2>/dev/null | head -200)
# vendor/ 是上游原样源码（其中一个文件把 shebang 写在第二行），不归本仓检查
vendor_skipped=0
for file in "${MJS_FILES[@]}"; do
  [[ -f "$file" ]] || continue
  case "$file" in vendor/*) vendor_skipped=$((vendor_skipped + 1)); continue ;; esac
  if node --check "$file" >/dev/null 2>&1; then ok "mjs $file"; else bad "mjs $file"; node --check "$file" || true; fi
done
[[ $vendor_skipped -gt 0 ]] && ok "mjs 跳过 $vendor_skipped 个 vendor 文件（上游原样）"

# ---- 2. privacy scan --------------------------------------------------------
PEM_HEAD='-----BEGIN '
SK_PROJ='sk-pr''oj-'
LP='_ID='
DIR_MARK='DSH_PROFILE_''DIR='
CRED_FILE='.credential''s.yaml:'
ANON='anonymous-''user-id'
SECRET_PATTERN="(sk-[A-Za-z0-9_-]{16,}|${SK_PROJ}|ghp_[A-Za-z0-9]{16,}|github_pat_[A-Za-z0-9_]{16,}|AKIA[0-9A-Z]{16}|xox[baprs]-[A-Za-z0-9-]{8,}|${PEM_HEAD}[A-Z ]*PRIVATE KEY-----|api[_-]?key[\"'[:space:]]*[:=][[:space:]]*[\"'][^\"']{8,})"
PATH_PATTERN='(/home/[a-z][A-Za-z0-9._-]{2,}/|/Users/[A-Za-z][A-Za-z0-9._-]{2,}/|[A-Za-z]:\\\\Users\\\\\\\\)'
# Generic example accounts are documentation, not somebody's home.
PATH_ALLOW='/(home|Users)/(ubuntu|user|users|example|admin|vps|root|deploy|node|test|testuser)/'

scan_targets=()
while IFS= read -r file; do scan_targets+=("$file"); done < <(git ls-files --cached --others --exclude-standard 2>/dev/null | head -4000)
if [[ ${#scan_targets[@]} -eq 0 ]]; then
  while IFS= read -r file; do scan_targets+=("$file"); done < <(find . -path ./.git -prune -o -type f -print | sed 's|^\./||')
fi

if [[ ${#scan_targets[@]} -eq 0 ]]; then
  bad "隐私扫描没有可读文件"
else
  if hits="$(grep -nE "$SECRET_PATTERN" "${scan_targets[@]}" 2>/dev/null | grep -v 'dsh-verify: allow')"; then
    bad "发现凭据形态字符串："; printf '%s\n' "$hits"
  else
    ok "隐私扫描：无凭据形态字符串"
  fi

  if hits="$(grep -nE "$PATH_PATTERN" "${scan_targets[@]}" 2>/dev/null | grep -vE "$PATH_ALLOW" | grep -v 'dsh-verify: allow')"; then
    bad "发现个人绝对路径："; printf '%s\n' "$hits"
  else
    ok "隐私扫描：无个人绝对路径"
  fi

  marker_fail=0
  for marker in "DSH_SESSION${LP}" "$DIR_MARK" "$CRED_FILE" "$ANON"; do
    if hits="$(grep -nF "$marker" "${scan_targets[@]}" 2>/dev/null | grep -v 'dsh-verify: allow')"; then
      bad "发现会话或身份标记：$marker"; printf '%s\n' "$hits"; marker_fail=1
    fi
  done
  [[ $marker_fail -eq 0 ]] && ok "隐私扫描：无会话与身份标记"
fi

# ---- 3. vendored purge source ----------------------------------------------
for version in 1.7.26 1.7.33; do
  dir="vendor/dsh-purge-community/$version"
  if [[ ! -d "$dir" ]]; then bad "缺少 vendor/dsh-purge-community/$version"; continue; fi
  missing=()
  for required in package.json LICENSE lib/anchors.js lib/patches/index.mjs bin/community.js; do
    [[ -f "$dir/$required" ]] || missing+=("$required")
  done
  templates=$(ls "$dir/lib/patches"/*.mjs 2>/dev/null | wc -l)
  if [[ ${#missing[@]} -eq 0 && $templates -ge 8 ]]; then
    ok "vendor purge $version（${templates} 个补丁模板，$(du -sh "$dir" | cut -f1)）"
  else
    bad "vendor purge $version 不完整（${missing[*]:-} templates=$templates）"
  fi
done

# ---- 4. bundled sidebar plugins --------------------------------------------
for name in dsh-system-monitor dsh-workspace-porter; do
  tgz="$(ls bundles/$name-*.tgz 2>/dev/null | tail -1 || true)"
  if [[ -z "$tgz" ]]; then bad "缺少 bundles/$name-*.tgz"; continue; fi
  listing="$(tar -tzf "$tgz" 2>/dev/null || true)"
  missing=()
  for required in package.json index.js client.js cordis.patch.yml locale/en.json locale/zh.json icon.svg; do
    printf '%s\n' "$listing" | grep -q "/$required$" || missing+=("$required")
  done
  if [[ ${#missing[@]} -eq 0 ]]; then
    ok "bundle $(basename "$tgz")（$(printf '%s\n' "$listing" | wc -l) 条目）"
  else
    bad "bundle $(basename "$tgz") 不完整（缺 ${missing[*]}）"
  fi
done

# ---- 5. offline plugin tarballs --------------------------------------------
for tgz in plugins/dsh-purge-community-*.tgz plugins/yaml-*.tgz plugins/dsh-qwen-studio-*.tgz; do
  if [[ -f "$tgz" ]]; then ok "离线包 $(basename "$tgz")"; else bad "缺少离线包 $tgz"; fi
done

# ---- 6. payload -------------------------------------------------------------
[[ -f payload/prompt-inject.md ]] && ok "payload/prompt-inject.md（$(wc -c <payload/prompt-inject.md) 字节）" || bad "缺少 payload/prompt-inject.md"
[[ -f payload/cordis.patch.yml ]] && ok "payload/cordis.patch.yml" || bad "缺少 payload/cordis.patch.yml"
for preset in unrestricted redteam; do
  [[ -f "payload/agent-presets/$preset/preset.yml" ]] && ok "preset $preset" || bad "缺少 preset $preset"
done
skills=$(ls payload/redteam/skills/*.md 2>/dev/null | wc -l)
[[ $skills -ge 20 ]] && ok "红队技能 $skills 个" || bad "红队技能只有 $skills 个"
[[ -x payload/redteam/setup.sh ]] && ok "payload/redteam/setup.sh 可执行" || bad "payload/redteam/setup.sh 不可执行"
[[ -d payload/purge/preset-migrations ]] && ok "purge 预设迁移产物" || bad "缺少 payload/purge/preset-migrations"

echo
if [[ $fail -eq 0 ]]; then echo "VERIFY PASSED"; else echo "VERIFY FAILED（$fail 项）"; exit 1; fi
