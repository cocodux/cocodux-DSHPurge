#!/usr/bin/env bash
# Put a GitHub credential where this machine (and the push script) can use it.
#
#   bash scripts/setup-github-auth.sh ssh      # 生成 SSH key，把公钥贴到 GitHub
#   bash scripts/setup-github-auth.sh token    # 从标准输入读一个 PAT，存成 600 文件
#   bash scripts/setup-github-auth.sh verify   # 验证现有凭据是谁
#   bash scripts/setup-github-auth.sh persist  # 让 git 长期记住（明文 ~/.git-credentials）
#   bash scripts/setup-github-auth.sh clean    # 删掉 token 文件
#
# 三条路的区别：
#   ssh      不落 token，长期有效，最干净；需要把公钥贴到 GitHub 一次
#   token    一次性，可随时在 GitHub 撤销；写进 ~/.github-token（600）
#   persist  把 token 写进 git 的 credential store，之后 git push 免输入
#
# 任何一条路都不要求把 token 贴进对话：贴进对话会进会话日志和 $DSH_HOME/sessions。
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TOKEN_FILE="${GITHUB_TOKEN_FILE:-$HOME/.github-token}"
REMOTE_SLUG="${DSH_REMOTE_SLUG:-cocodux/cocodux-DSHPurge}"

say() { printf '%s\n' "$*"; }
die() { printf '%s\n' "$*" >&2; exit 1; }

read_token() {
  [[ -f "$TOKEN_FILE" ]] || die "没有 $TOKEN_FILE：先跑 bash scripts/setup-github-auth.sh token"
  tr -d '[:space:]' < "$TOKEN_FILE"
}

cmd_ssh() {
  local key="$HOME/.ssh/id_ed25519"
  mkdir -p "$HOME/.ssh"
  chmod 700 "$HOME/.ssh"
  if [[ -f "$key" ]]; then
    say "已存在 $key，复用"
  else
    say "生成 ed25519 密钥（无口令；本机已经有登录口令就别再加一层）"
    ssh-keygen -q -t ed25519 -C "cocodux-DSHPurge@$(hostname -s 2>/dev/null || echo host)" -f "$key" -N ""
  fi
  say ""
  say "① 复制下面这一整行，贴到 https://github.com/settings/ssh/new"
  say "   Title 随便写（如 cocodux-DSHPurge），Key type 选 Authentication Key"
  say ""
  say "────────────────────────────────────────────────────────────"
  cat "$key.pub"
  say "────────────────────────────────────────────────────────────"
  say ""
  say "② 贴好之后回来验证："
  say "   ssh -T git@github.com"
  say "   （第一次会问 yes/no，答 yes；成功会打印 Hi <username>!）"
  say ""
  say "③ 把本仓库的远端改成 SSH（脚本已经知道要改成哪个）："
  say "   git -C $REPO_ROOT remote set-url origin git@github.com:$REMOTE_SLUG.git"
  say "   git -C $REPO_ROOT remote -v"
}

cmd_token() {
  say "在 https://github.com/settings/tokens 生成一个 token："
  say "  · classic token 勾选 repo（要建仓库再勾 workflow）"
  say "  · fine-grained token 选仓库 $REMOTE_SLUG，权限 Contents: Read and write"
  say ""
  say "然后把 token 粘进下面这一行（不会回显，也不进 shell 历史）："
  local token=""
  IFS= read -r -s -p "token: " token || true
  say ""
  token="$(printf '%s' "$token" | tr -d '[:space:]')"
  [[ -n "$token" ]] || die "没读到内容，什么都没写"
  case "$token" in
    ghp_*|github_pat_*|gho_*|ghu_*|ghs_*) ;;
    *) say "警告：这个前缀不像 GitHub token（ghp_ / github_pat_ / gho_），仍然照写" ;;
  esac
  umask 077
  printf '%s\n' "$token" > "$TOKEN_FILE"
  chmod 600 "$TOKEN_FILE"
  say "已写入 $TOKEN_FILE（600）。验证："
  say "  bash scripts/setup-github-auth.sh verify"
  say ""
  say "推完之后可以立刻删掉：bash scripts/setup-github-auth.sh clean"
}

cmd_verify() {
  if [[ -f "$TOKEN_FILE" ]]; then
    local token me
    token="$(read_token)"
    me="$(curl -sS -H "authorization: Bearer $token" \
              -H "accept: application/vnd.github+json" \
              https://api.github.com/user 2>/dev/null || true)"
    if printf '%s' "$me" | grep -q '"login"'; then
      say "token 有效，身份：$(printf '%s' "$me" | sed -n 's/.*"login": *"\([^"]*\)".*/\1/p' | head -1)"
      printf '%s' "$me" | grep -q '"message"' && say "（注意：API 同时回了 message 字段）"
    else
      say "token 无效或没权限：$(printf '%s' "$me" | head -c 200)"
      exit 1
    fi
  else
    say "没有 $TOKEN_FILE"
  fi

  say ""
  if ssh -o BatchMode=yes -o StrictHostKeyChecking=accept-new -T git@github.com 2>&1 | grep -q "successfully authenticated"; then
    say "SSH 也已就绪：$(ssh -o BatchMode=yes -T git@github.com 2>&1 | head -1)"
  else
    say "SSH 未配置（不影响 token 那条路）"
  fi

  say ""
  say "远端可达性："
  if git -C "$REPO_ROOT" ls-remote origin >/dev/null 2>&1; then
    say "  ls-remote origin 成功（读可达）"
  else
    say "  ls-remote origin 失败（检查网络或远端 URL）"
  fi
}

cmd_persist() {
  local token
  token="$(read_token)"
  git config --global credential.helper store
  umask 077
  printf 'https://x-access-token:%s@github.com\n' "$token" > "$HOME/.git-credentials"
  chmod 600 "$HOME/.git-credentials"
  say "已写 ~/.git-credentials（600），之后 git push 不再询问。"
  say "撤销：git config --global --unset credential.helper && rm -f ~/.git-credentials"
}

cmd_clean() {
  if [[ -f "$TOKEN_FILE" ]]; then
    rm -f "$TOKEN_FILE"
    say "已删除 $TOKEN_FILE"
  else
    say "$TOKEN_FILE 本来就不存在"
  fi
}

case "${1:-}" in
  ssh) cmd_ssh ;;
  token) cmd_token ;;
  verify) cmd_verify ;;
  persist) cmd_persist ;;
  clean) cmd_clean ;;
  -h|--help|"") sed -n '2,20p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//' ;;
  *) die "未知子命令：$1（ssh | token | verify | persist | clean）" ;;
esac
