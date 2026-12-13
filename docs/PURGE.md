# dsh-purge：它是这个项目的核心补丁层

这份文档讲清楚三件事：**purge 是什么、源码在仓库哪里、装完之后它把什么改成了什么**。
日常操作看 `vendor/dsh-purge-community/<版本>/AGENTS.md`，兼容边界看
`vendor/dsh-purge-community/<版本>/docs/compatibility.md`（那是上游原文，比任何转述都准）。

---

## 1. 它做什么

`dsh-purge-community` 是 DSH 的自托管宿主补丁层：它在 DSH 的安装包（`node_modules` 里
`@deepseek-ai/dsh-*` 的 JS 文件）上做**字节级补丁**，把若干宿主内置的拦截、审批、提示词
裁剪、工具面限制按补丁表改写，并附带 25 层状态自检、本机备份与一键回滚。

| 项 | 值 |
|---|---|
| 包名 | `dsh-purge-community` |
| 许可证 | MIT（上游版权保留在 `LICENSE` / `NOTICE.md`） |
| 上游 | [kingcharleslzy-ai/dsh-purge](https://github.com/kingcharleslzy-ai/dsh-purge)（社区版独立维护） |
| 声明范围 | `dsh.compatibility.dsh = ">=0.2.1-rc.1 <0.3.0"` |
| profile | `desktop`、`web`（Linux 上只用 `web`） |
| 补丁规模 | 1.7.33 的 README 记 73 条宿主补丁；0.2.2-rc.3 隔离副本实测 74 条（该分支已移除 14 条权限补丁） |
| 补丁模板 | `lib/patches/` 下 8 个模块：`code` `engine` `index` `new-tools` `opt-in` `prompt` `shared` `stability` |
| 锚点 | `lib/anchors.js`，支持 `$DSH_HOME/dsh-purge/anchor-overrides.json` 本地重锚 |

补丁表按结果分级：`applied`（命中并写入）、`skipped`（本宿主没有这个位置，如桌面专属项）、
`na`（不适用）。二次应用必须幂等——这是 `scripts/verify.sh` 和 CI 都会验的性质。

---

## 2. 源码在仓库哪里

```
plugins/
  dsh-purge-community-1.7.26.tgz      install.sh 实际安装的包（离线资产，版本与声明对齐）
  dsh-qwen-studio-3.1.3.tgz
  yaml-2.9.1.tgz
vendor/dsh-purge-community/
  1.7.26/                             上面那个 tgz 解包后的源码，可直接读、可 diff
  1.7.33/                             本机实跑版本（dsh-home 的 pkgs 里那一份）解包源码
payload/purge/
  preset-migrations/unrestricted-*/   purge 对 agent preset 的迁移产物（manifest + preset + 宿主树）
```

为什么两版都留：

- `install.sh` 装 **1.7.26**——它与本项目锁定的 DSH `0.2.2-rc.3` 组合是声明过、实测过的；
- 本机跑的是 **1.7.33**（`$DSH_HOME/dsh-purge/installed-rev = apply:1.7.33`），补丁逻辑与
  兼容矩阵更完整，是升级目标；
- 两版放一起，才能回答「这条补丁在哪个版本里、差分是什么」这类问题。解包时排除了上游的
  预览 PNG（`docs/preview/*.png`），其余 md/html/js/mjs/json 全在。

上游源码按原样入库（不改一个字节），因此也保留了它的瑕疵：`scripts/export-engagement-report.mjs`
把 shebang 写在第二行，`node --check` 会报错——那是上游文件本身的问题，`verify-bundles.sh`
因此对 `vendor/` 不做 parse 检查，只校验完整性（模板数、锚点、bin 入口、LICENSE）。

```bash
# 两版之间到底差了什么
diff -rq vendor/dsh-purge-community/1.7.26 vendor/dsh-purge-community/1.7.33
# 某个版本发行说明
ls vendor/dsh-purge-community/1.7.33/docs/releases/
```

---

## 3. 安装与重打

`install.sh` 的第 4 步装 tgz，第 8 步重打补丁：

```bash
# 只重打，不重装整机
DSH_HOME=~/dsh-home DSH_PROFILE=web \
PURGE_PROFILE_DIR=~/dsh-home/profiles/web \
PURGE_DSH_CLI=~/.local/lib/node_modules/@deepseek-ai/dsh/lib/bin.js \
node ~/dsh-home/profiles/web/node_modules/dsh-purge-community/bin/community.js apply
```

校验与回滚：

```bash
node .../bin/community.js selfcheck     # 25 层状态自检
node .../bin/community.js diagnose      # 定位到具体补丁与宿主位置
node .../bin/community.js revert        # 回滚（配合 scripts/uninstall.sh）
```

也可以从界面操作：purge 在左侧栏有一整页设置（`client.js` + `cordis.patch.yml` 注册，
`platform: web`），补丁列表、状态、备份都在那里。

> **注意**：purge 点「应用」会 `SIGTERM` 自己再 spawn 新进程。这就是本项目不用 systemd、
> 改 `nohup setsid` + cron 看门狗的原因（见 README「为什么不用 systemd」）。

---

## 4. 它落在 `$DSH_HOME` 的哪些位置

| 路径 | 内容 | 进仓库？ |
|---|---|---|
| `dsh-purge/applied.json` | 已应用版本与 `apply:<rev>` 标记 | 否（运行期状态） |
| `dsh-purge/installed-rev` | 当前已应用修订 | 否 |
| `dsh-purge/override-state.json` | 自定义补丁是否被改动过的哈希 | 否 |
| `dsh-purge/update-status.json` | 版本对账与是否需重启 | 否 |
| `dsh-purge/anchor-overrides.json` | 本地重锚覆盖（把 pattern 换成宿主真实片段） | 否，自行备份 |
| `dsh-purge/*.dshpurge.bak` | 打补丁前的原始文件备份 | 否（`.gitignore` 已排除） |
| `dsh-purge-community/objects/` | 补丁对象库（原文件/补丁后内容的哈希存储） | 否 |
| `dsh-purge-community/backups/` | 应用前快照 | 否 |
| `dsh-purge-community/preset-migrations/` | 预设迁移产物 | **是**，`payload/purge/` |

仓库只带「重装后要让行为一致」的那一份（迁移产物），其余是每台机器自己的运行期状态。

---

## 5. 与本项目其它部分的关系

- **`payload/cordis.patch.yml`** 把 purge 的 bundle 行插进 profile；权限预设
  （`danger-full-access`）也在这份补丁层里。
- **`payload/agent-presets/`** 里 `unrestricted` / `redteam` 两套预设，配合 purge 的
  `preset-migrations` 使用：purge 负责把预设的工具策略落到宿主树上，预设负责定义角色。
- **`dsh-system-monitor`**、**`dsh-workspace-porter`** 是两个独立项目的 bundle
  （[仓库一](https://github.com/cocodux/cocodux-DSHPurge-system-monitor-plugin) /
  [仓库二](https://github.com/cocodux/cocodux-DSHPurge-workspace-porter-plugin)），本仓只带它们发布出来的
  `bundles/*.tgz`。它们与 purge 同处一个 profile，互不依赖；purge 关掉时照常工作。
- **`scripts/verify.sh`** 的「purge 补丁」段会跑 `selfcheck`（若装了），并把结果计入验收。

---

## 6. 已知边界（摘自上游，按本项目的组合转述）

- 桌面专属补丁在 Linux 上按预期 `skipped`：pwsh 工具、`hide-console`、Windows ACL 沙箱、asar handoff。
- 宿主升到 `0.3.0` 及以上不在声明范围；`0.2.2-rc.1` 的六条旧补丁（#14/#17/#60/#62/#67/#74）保持原定义。
- 锚点失效（宿主升级把片段改了）时，用 `anchor-overrides.json` 重锚，别改插件源码，
  否则下次 `apply` 会把差异当成损坏。
- 「能写盘」不等于「已适配」：未在 `dsh.compatibility.dshReleases` 里声明的版本，
  `selfcheck` 会标「未验证」，先跑 `diagnose` 再下结论。
