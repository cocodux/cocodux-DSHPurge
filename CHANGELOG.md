# 更新记录

版本号描述的是**这个迁移器自身**，与 DSH / purge 的版本无关；1.x 全系验证过的组合是
DSH `0.2.2-rc.3` + purge `1.7.26` + Node ≥ 24.9。

格式参考 [Keep a Changelog](https://keepachangelog.com/zh-CN/1.1.0/)，日期为 UTC。

---

## [1.6.6] — 2026-12-14

### 文档

- `docs/TROUBLESHOOTING.md` 新增第 13 节「工作区导入：`EACCES`、会话不出现、`flat-file layout`」，
  把跨机器搬场踩过的六层问题按现象、根因、对应版本写清楚：源机绝对路径不可创建、
  attach 后要刷新页面、flat 布局丢 session 目录层、header cwd 未改写、同机换路径的旧副本、
  以及三条诊断命令（注册表 sessionIds / `sessions/` 两层结构 / flat 残留 `find`）。

### 修复

- `CHANGELOG.md` 里一处真实主目录路径改成占位符 —— 隐私扫描自己抓出来的。

## [1.6.5] — 2026-12-14

### 变更

- `bundles/dsh-workspace-porter-1.2.5.tgz`：导入成功后提示「刷新页面后左侧工作区里就能看到这些
  会话」——attach 已写进 `storages/workspace.json`，但侧栏读进程内 registry，不刷新会以为没导进去。
  另为「同一台机器导到另一个目录」补一条 warning（旧 projectKey 下存在同 session 副本）。

## [1.6.4] — 2026-12-14

### 修复

- `bundles/dsh-workspace-porter-1.2.4.tgz`：一个布局不合法的会话日志会让 `persistence.list()`
  整体抛错，工作区迁移面板因此只剩一行红字。「清理」还得手动 SSH。1.2.4 让 `catalog` 容错，
  把 flat 残留列出来，并在页面顶部给一个「清理它们」按钮（`POST /repair`）。

## [1.6.3] — 2026-12-14

### 修复

- `bundles/dsh-workspace-porter-1.2.3.tgz`：装 1.2.2 再导入仍报 flat 布局。本机已登记过这些
  会话 id（上一次导入）时，插件把它们当 `skipped` 跳过 —— 日志既不重写也不搬进两层目录，
  DSH 继续加载旧的 flat 文件并拒绝。1.2.3 在换路径时一律重写，并清掉
  `sessions/<projectKey>/session.v4.jsonl.zstd` 这类残留。

## [1.6.2] — 2026-12-14

### 修复

- `bundles/dsh-workspace-porter-1.2.2.tgz`：修「导入完成但工作区是空的」。
  真实归档的 `session.directory` 是「projectKey/sessionId」两层，1.2.1 在换路径时整段替换成
  新的 projectKey，session 那一层被丢掉，日志落成 `sessions/<projectKey>/session.v4.jsonl.zstd`
  （flat 布局），DSH 一律拒绝加载，会话全部 `stayed unattached`。
  1.2.2 只替换第一段，并让 `registry.create` 失败时复用已注册的工作区。

## [1.6.1] — 2026-12-14

### 修复

- `bundles/dsh-workspace-porter-1.2.1.tgz`：修「跨机器导入仍报 EACCES」。
  ① 导入界面里「恢复到」显示的是建议路径，但提交时没带上它（state 只在手动编辑时才有值），
  Host 仍按归档里的原路径走；② 决定能否创建的祖先探测只看直接父级，`/home/cocou` 不存在时
  误判为「可以递归创建」，实际失败在不可写的 `/home`。
  1.2.1 按显示值提交，并在原路径建不出来时由 Host 改道到 `$HOME/<目录名>`（写进 warnings）。

## [1.6.0] — 2026-12-14

### 新增

- `bundles/dsh-workspace-porter-1.2.0.tgz`：**导入支持目标路径映射**。归档里记的是源机绝对
  路径，换机器导入时插件以前只会照原样 `mkdir`，于是去建源机的 home（如 `/home/cocou`），
  父目录 `/home` 属 root 不可写 → `EACCES: permission denied, mkdir '/home/cocou'`。
  现在 `inspect` 给 `suggestedPath`（`$HOME/<工作区目录名>`），导入面板每个工作区可改
  「恢复到」，`POST /import` 接受 `targets`；路径变化时会话日志写入新的 `projectKey` 桶，
  并逐帧改写 header 的 `cwd`，DSH 才不会判 `corrupt session log`。

## [1.5.6] — 2026-12-14

### 修复

- `bundles/dsh-workspace-porter-1.1.4.tgz`：导入时 `EACCES mkdir` 与「目录不存在」的
  误报。插件以前把 `fsp.stat()` 的任何失败都 catch 成 `false`，界面因此声称要新建目录，
  apply 再 `mkdir` 就抛裸 `EACCES`，真正原因被吞掉。1.1.4 保留错误码
  （`existsError`）、在 `mkdir` 前探测父目录可写性，并把诊断写进 Host 日志。

### 说明

- 现场还有一份历史遗留：日志里的堆栈指向 `<旧目录>/dsh-workspace-porter`（已删除的
  旧位置）。profile 重新 link 到源码目录并重启后，加载的才是 1.1.4。

## [1.5.5] — 2026-12-14

### 修复

- `bundles/dsh-workspace-porter-1.1.3.tgz`：修工作区迁移页面白屏——该插件的 `client.js` 里
  `UpdateBar` 调用了 `fill(...)` 却没有定义（`fill` 只在系统监控那份里），渲染时
  `ReferenceError`，主区域空白而侧栏正常。1.1.3 补上定义，并加 `tests/ui-helpers-test.mjs`
  静态校验辅助函数都有声明。

## [1.5.4] — 2026-12-14

### 新增

- `dshctl token --fresh`：打印带时间戳的访问地址（`&_=<epoch>`）。重启或更新插件之后，
  浏览器里那页还指着旧模块 `rev`，服务端已经不认了（实测旧 `rev` 请求 404、新 `rev` 200），
  用这个地址打开一定拿到新页面，不必和缓存放手。

### 说明

- 这是流程问题不是插件 bug：改过 `client.js` 就会换 `rev`，旧页面因此白屏。以后更新完直接
  用 `dshctl token --fresh` 给的地址。

## [1.5.3] — 2026-12-14

### 变更

- `bundles/` 换成两个插件的 **1.1.2**：`dsh-system-monitor-1.1.2.tgz`、
  `dsh-workspace-porter-1.1.2.tgz`。
- 1.1.2 在「版本与更新」的状态行后显示**上次检查时间**（`已是最新 · 上次检查 19:56`）。
  工作区迁移面板此前没有这一行，现在与系统监控一致。

## [1.5.2] — 2026-12-14

### 变更

- `bundles/` 换成两个插件的 **1.1.1**：`dsh-system-monitor-1.1.1.tgz`、
  `dsh-workspace-porter-1.1.1.tgz`。
- 1.1.1 修的是「检查更新」在 GitHub 匿名 API 配额（60 次/小时）用完时直接报 403 的问题：
  现在降级到 `releases/latest` 的 302 重定向判定版本，并按命名规则构造资产地址；
  配置 `GH_TOKEN` / `GITHUB_TOKEN` 则使用认证额度（5000 次/小时）。

## [1.5.1] — 2026-12-14

### 新增

- `dshctl update --from-release`：给**没有 git 检出**的安装（用源码包解压部署的机器）用。
  下载对应发行版源码包 → 用同批 `SHA256SUMS` 校验 → 解压到
  `~/.cache/cocodux-dshpurge/<版本>/`，不覆盖现有安装；切换时按提示跑
  `install.sh --skip-daemon --skip-access`。记 `$DSH_HOME/logs/updates.log`。

### 变更

- `dshctl update` 在找不到 `.git` 时不再只报错，直接指向 `--from-release`；
  `--from-release` 在查不到发行版时给出手动下载地址，不假装成功。

## [1.5.0] — 2026-12-14

### 新增

- `dshctl version`：一处看全「迁移器版本（`git describe`，含 dirty 标记）+ 提交 + 远端 +
  dsh / node / pnpm + purge / qwen / 两个插件的已装版本 + 服务状态 + profile」。
- `dshctl update [--check|--apply]`：迁移器自己的在线更新。先问 GitHub Releases API 要最新 tag，
  API 不可达就退回 `git ls-remote --tags`（都不需要 token）；显示将要拉取的提交；
  要求工作区干净后 `fetch --tags` + `merge --ff-only`；记 `$DSH_HOME/logs/updates.log`；
  最后提示重跑 `install.sh --skip-daemon --skip-access` 与 `dshctl restart`。
- `dshctl` 新增 `DSH_BIN` 与 `REPO_DIR` 解析：脚本放在仓库里或拷到 `~` 都可用，
  目录改名后仍能找到 launcher（新目录优先，旧目录兜底）。

### 修复

- `dshctl version` 不再依赖未定义的 `DSH_BIN`（此前会报 unbound variable 并漏掉 dsh 版本）。

## [1.4.0] — 2026-12-14

### 变更

- `bundles/` 换成两个插件的 **1.1.0**（`dsh-system-monitor-1.1.0.tgz`、
  `dsh-workspace-porter-1.1.0.tgz`）。1.1.0 给两个插件都加了「版本与更新」：页面显示当前版本、
  查 GitHub 最新发行版、有新版时一键下载并 `dsh plugin add`，装完提示重启。
- 插件自己的更新行为写在各仓 README（仓库白名单、资产名模式、只走本仓 `releases/download/`）。

### 说明

- 主体装完就是 1.1.0，页面显示「已是最新」；要体验更新流程，可以先装旧的 1.0.0 再点检查。

## [1.3.0] - 2026-12-14

把所有源码收进一个仓库：除迁移器本体，还带上两个自研侧栏插件的完整源码、原本要用户自备的
`payload/`、以及多形态部署脚手架。隐私面同步收紧，仓库里不再有任何需要事后清理的内容。

### 新增

- **侧栏插件拆成两个独立项目**（本仓只带发布出来的 tgz）：
  [dsh-system-monitor](https://github.com/cocodux/cocodux-DSHPurge-system-monitor-plugin) 与
  [dsh-workspace-porter](https://github.com/cocodux/cocodux-DSHPurge-workspace-porter-plugin)。
  两个插件各自声明 `dsh.compatibility`、各自有 CI 与 release，可装到任何 web profile 的 DSH。
  本仓的 `bundles/` 放它们的 tgz，装完即用，源码不在这里。
- `dsh-system-monitor`：左栏系统监控。Host 每 2 秒采样进 90 点环形缓冲
  （CPU 整体 + 每核、`/proc/meminfo` 内存、挂载卷 `statfs`、Top 5 常驻进程、`/etc/os-release`），
  Client 侧栏面板三个仪表盘各带历史面积图。`GET /api/system-monitor/snapshot`，只存内存、不落盘。
- `dsh-workspace-porter`：工作区导出/导入。Host 五条路由 + 1372 行引擎：
  会话日志按格式代际逐字节、内容寻址附件、固定/归档、指向会话的定时任务、可选工作目录文件，
  单个 `.tar.gz`；单工作区 5 GiB 上限，导入幂等且不覆盖既有文件，失败保留暂存可重试。
- `install.sh` 第 4.5 段：两个 bundle `link:` 安装 + 登记进 `dsh.profile.bundles`
  （只装进 `node_modules` 不登记不会激活）。
- `scripts/install-bundles.sh` / `uninstall-bundles.sh` / `register-bundles.mjs`：
  单独装卸这两个插件，`--dry-run`、`--mode copy`、`--purge`，登记前备份 `package.json`。
- `scripts/verify-bundles.sh`：语法检查、49 项离线断言、隐私扫描（凭据形态串 / PEM 私钥头 /
  个人绝对路径 / 会话与身份标记）、插件 `files` 清单完整性、`npm pack` 预演。行内可用
  `dsh-verify: allow` 标注「这是正则或忽略规则，不是本机数据」。
- `tests/`（随 dsh-workspace-porter 走）：`porter-test.mjs` 49 项离线断言 +
  `porter-real.mjs` 19 项真实 home 只读演练。
- `deploy/`：systemd 单元（`ProtectSystem=strict` 等加固项）、Dockerfile（node 22 + dsh + pnpm）、
  容器入口（首次启动初始化 profile、装包、解析被 DSH 接受的绑定地址）、compose 文件、
  nginx TLS 反代示例（含 `--public-url` / `--trusted-host` 必配说明）。
- `docs/DEPLOY.zh.md`：裸机 / systemd / Docker / 反代 / 升级 / 回滚 / 9 条排障表。
- `scripts/package.sh`：源码包 + 两个 bundle 包 + `SHA256SUMS`。
- `.github/workflows/`：Node 22/24 矩阵 CI，tag 触发发布并附产物。

### 变更

- **purge 源码入库**：`vendor/dsh-purge-community/1.7.26/`（`install.sh` 安装版）与
  `1.7.33/`（本机实跑版）是 tgz 解包后的完整源码——8 个补丁模板、`lib/anchors.js` 重锚机制、
  redteam 模块、预设迁移、发行说明全在，可直接 `diff -rq` 看两版差异；上游预览 PNG 已剔除。
  另加 `docs/PURGE.md`：补丁规模（73 条，0.2.2-rc.3 隔离副本实测 74 条）、`applied/skipped/na`
  语义、`$DSH_HOME/dsh-purge/` 下哪些是运行期状态（不进仓库）、如何重打/自检/回滚。
- `payload/purge/preset-migrations/unrestricted-*/`：purge 对 agent preset 的迁移产物，
  重装后预设的工具策略与源机一致。
- `payload/` 从「需要自己放」变成随仓库分发：`prompt-inject.md`（指令注入层）、
  `agent-presets/{unrestricted,redteam}`、`redteam/skills`（23 个技能 + 真实 25 KB 的 `setup.sh` 工具链安装器）、
  `qwen-studio/state/runtime-config.json`。`payload/README.md` 说明每份文件落点。
- `scripts/verify.sh` 增加「侧栏插件」段：同时断言包在 `node_modules` 里**且**包名在
  `dsh.profile.bundles` 里——这是漏装最常见的原因。
- `tests/` 里两个脚本不再假设任何路径：`porter-real.mjs` 必须显式传 `DSH_HOME`，
  临时文件统一走 `os.tmpdir()`，会话项目目录键按输入推导；断言从「目录存在」收紧为
  「三个会话都落在记录的原项目目录下」。
- `docs/TROUBLESHOOTING.md` 的示例路径改用 `$DSH_HOME`，不再写死某个发行版的默认主目录。

### 隐私

- 仓库只含源码：无 API key、token、cookie、`.credentials.yaml`、`.env`、会话日志、附件、
  工作区快照、`preset-declare.json` 一类运行期状态，也无个人主目录路径。
- `.gitignore` 复述同样的边界（`dsh-home/`、`sessions/`、`storages/`、`attachments/`、凭据、日志）。
- 两个 bundle 都不出站、不遥测、不监听独立端口；路由挂在 composition 的 web server 上，
  先过 `connection.requestRejection`（Host/Origin + 浏览器认证 cookie）。

---

## [1.2.0] - 2026-12-13

### 新增

- `scripts/access.sh`：访问模式统一入口（`apply | show | doctor | rollback | template | jump-apply`），
  预设 `local / public / public-tls / gateway / gateway-jump / wg`，配置唯一来源 `$DSH_HOME/access.conf`。
- `install.sh`：新增 `--access <profile>`、`--edge-whitelist`、`--basic-user`、`--skip-access`，
  安装即完成访问配置（默认 `local`）。
- `dshctl access`、`verify.sh` 访问段（调用 doctor + 断言面板监听地址）。
- `docs/ACCESS.md` 配置手册。

### 修复（两台 VPS 实测暴露）

- **ufw 默认 `deny routed` / `deny incoming`** 吞掉转发与 DNAT 流量 → 改为独立链插到 INPUT/FORWARD 最前，
  不依赖 ufw 策略；`jump-apply` 同理。
- **`REDIRECT --to-ports` 指向网卡地址**，与只听 `127.0.0.1` 的 nginx 不匹配，连接被 RST（0.09 s）→
  改 `DNAT --to-destination 127.0.0.1:<port>`。
- **`route_localnet` 只设 `all` 不够** → 自动探测默认网卡并同时写入 `all` 与网卡项，落到 `/etc/sysctl.d/`。
- **Host 头透传跳板地址** → `apply` 自动把 `EDGE_PUBLIC_HOST` 写进 `DSH_PUBLIC_URL` / `DSH_TRUSTED_HOST`。
- **`Authorization` 透传给后端** → nginx 显式置空。
- **回环自检被 DROP 误伤** → `DSH_EDGE_IN` 首条 `-i lo -j ACCEPT`。
- `dshctl` / `watchdog` 的 `127.0.0.1` 硬编码 → 改用 `$DSH_BIND`；watchdog 在 bind 地址不存在时跳过本轮。

### 验收（两台 Vultr 1C/951MB，Ubuntu 22.04）

- `apply` → `doctor` 12 项全绿；重复 `apply` 规则不重复计数。
- 无口令 401 / 正确口令 200；直连 DSH 443/80/3080 全部不可达；白名单外源被拒。
- 两台 VPS 重启后：nginx、DNAT、`route_localnet`、ufw、iptables 全部自恢复，链路仍 401/200。
- `rollback` 后链路立即失效，重新 `apply` 恢复。
- 性能：经跳板 TTFB 0.95 s vs 直连 0.36 s；5 MB 下载 3.2–3.8 s vs 2.0–2.5 s（多一跳 RTT + TLS）。

---

## [1.1.2] - 2026-12-12

### 新增

- `verify.sh` 开头增加「迁移器」段：用 `git describe --tags --always` 报当前版本与工具目录，
  非 git 检出（安装包解压）时给出 `[--]` 提示而不是失败。

### 文档

- README 顶部与「更新记录」表同步到 v1.1.2。

---

## [1.1.1] - 2026-12-12

### 安全 / 隐私

- `scripts/fix-paths.sh`：去掉硬编码的 Windows 用户名（`C:\Users\<某个名字>\.dsh`），改为
  正则识别 `C:\Users\<任意用户>\.dsh`，同时覆盖 JSON 双反斜杠（`\\`）与正斜杠（`/`）三种写法；
  保留 `DSH_OLD_HOME` 手工指定旧前缀，并在结尾打印识别到的旧前缀。顺带修掉「换个人就不生效」。
- 上传前对 19 个跟踪文件 + 全部历史提交做隐私扫描：token/密钥前缀、私钥块、URL 内嵌凭据、
  IPv4、邮箱、主机名、会话 ID、个人路径，均为 0 命中；`.env`、`.credentials.yaml`、
  `sessions/`、`storages/`、`attachments/`、`*.tgz` 未被跟踪（`.gitignore` 覆盖）。
- `docs/WORKSPACE.md` 的示例路径由本机真实目录改为中性的 `/srv/myproj`。

### 校验

- `fix-paths.sh` 用 JSON / 反斜杠 / 正斜杠三份样本实测改写正确，未命中的文件不动。

---

## [1.1.0] - 2026-12-12

### 新增

- **工作区导出 / 导入**，补上 `install.sh` 不碰的运行时数据（会话记忆、工作区登记、附件）：
  - `scripts/workspace.sh`：入口，`list | export | inspect | import`
  - `scripts/workspace.py`：tar 打包、注册表合并、sha256 校验、冲突预检、注册表备份与原子替换
  - `scripts/session-log.mjs`：会话日志 zstd 帧读写（读 header 的 `cwd`/`agentPreset`、换路径改写）
- `dshctl ws <子命令>` 透传入库工具；受管实例在跑时导入会被拒绝（`--force` 可覆盖）。
- `verify.sh` 增加「工作区」验收段：工具是否就位、注册表工作区数 / 登记会话数、`sessions/` 目录数。
- `docs/WORKSPACE.md`：工作区三要素、归档结构、导入流程、参数表、坑与限制。
- README 增加「工作区导出 / 导入」章节。

### 设计要点

- **落盘目录**按每个会话日志头部真实的 `cwd` 计算 `projectKey`（复刻 DSH 的编码算法：
  `/`→`-`，非 ASCII→`~XXXX`，251 字符截断），不盲信工作区登记路径。
- **换路径必须改写 header**：日志第一帧 header 带 `identity.cwd`，DSH 打开时校验
  「cwd 推出的目录 == 文件实际目录」，不一致直接判 `corrupt session log` 并让整个
  `workspaceRegistry` 激活失败。`--map` / `--target` 因此逐帧解压→改 cwd→按原帧结构
  和 checksum 重压，改完复核；`--keep-history-text` 只改头部、历史文本原样保留。
- **孤儿会话**：DSH 只在首次初始化（`initialized: false`）时按 cwd 自动接管磁盘会话，
  之后手工放进 `sessions/` 或登记项被删的会话在界面里不可见。`export --all` 会把它们按
  header cwd 补成 `synthetic` 工作区一并带走，`list` 提示孤儿数量。
- **agent preset 随会话走**：会话 header 记着 `agentPreset`，目标机缺该目录会导致恢复组不出
  agent。归档带 `payload/agent-presets/<name>/`（排除 `*.dshpurge.bak`），导入只补缺失、
  不覆盖本机版本。
- **幂等与安全**：先校验后规划，冲突在任何写入之前中止；会话 id 一致则跳过；注册表写入前
  备份 `workspace.json.bak.<时间戳>`，tmp + `os.replace` 原子替换；`--dry-run` 全程可预览。

### 修复（本版本开发过程中暴露的问题）

- 会话日志 header 的 `cwd` 校验导致换路径导入后 DSH 启动报
  `corrupt session log` / `4 entries did not activate`。
- `export` 只按注册表导出会漏掉孤儿会话。
- 会话引用的自定义 agent preset 未随包携带。
- 导入冲突原先在复制循环里才发现，可能留半截状态 → 改为预检前置。
- `dir_digest` 把 `session.lock` 算进摘要，DSH 打开会话后会让「内容一致」判定失效。

### 验收（本机实测）

- 12 个工作区会话 / 5006 事件 / 759 条消息，导出→导入后**逐事件 sha256 完全一致**；
  附件对象 sha256 集合一致；重复导入幂等（不产生副本）。
- 导入的 registry 通过 DSH 官方 zod schema（`workspaceDomainState` / `workspaceRecord`）。
- 三种 home 各启动一次 `dsh web`：干净启动、无 corrupt / 未激活告警。
- `--map` 改写后所有会话头部 `cwd` 复核一致；`--restore-files` 文件树落地，默认排除
  `.git` / `node_modules` / `.venv` 等。
- 用 DSH 自己的 headless 恢复器在**导入的 home** 上跑真实模型调用，模型复述出归档会话里的
  具体项目、主机、任务号与排障过程，事件追加写进导入副本（207KB → 225KB），确认记忆可回放。

---

## [1.0.0] - 2026-12-04

### 新增

- `install.sh` 九段式迁移：依赖检查 → Node 24 → pnpm 11 → DSH `0.2.2-rc.3` → profile `web` +
  本地 tgz 插件（purge 1.7.26 / qwen-studio 3.1.3 / yaml）→ 铺配置（`prompt-inject.md`、
  `.agent-presets`、`redteam/`、qwen 状态）→ 路径修正 + `.env` → 重打 purge 补丁 →
  守护 + `--dump-config` 自检。
- `bin/dsh.sh` 启动器（等价便携版「启动 DSH.bat」）。
- `scripts/dshctl.sh`：`status|start|stop|restart|logs|token|verify|watchdog`。
- `scripts/watchdog.sh` + cron：进程自持（不用 systemd，规避 purge 自重启被 cgroup 清理）。
- `scripts/nginx-dsh.sh`：可选公网反代、`server_name` 挂 80、502 中转页、参数持久化。
- `scripts/verify.sh`：运行时 / 配置 / 插件 / purge 状态 / 合成树 / 端口验收。
- `scripts/uninstall.sh`：revert 补丁、卸载、可选删数据。
- `payload/cordis.patch.yml`：desktop → web 语义的补丁层。

### 已知边界

- 不迁移 `app/`（Windows Electron）、`dsh-runtimes/`、`node_modules/.pnpm`、
  `sessions/` `storages/` `attachments/`、`*.dshpurge.bak`。
  —— 其中会话与附件在 1.1.0 由「工作区导出/导入」补上。
- 桌面专属补丁按预期 skip：pwsh 工具、`hide-console`、Windows ACL 沙箱、win asar handoff。

---

## 版本对照

| 迁移器 | 日期 | 主要内容 | 提交 |
|---|---|---|---|
| 1.1.2 | 2026-12-12 | verify 报迁移器版本、README 同步 | 本提交 |
| 1.1.1 | 2026-12-12 | 隐私清理、`fix-paths.sh` 通用化 | `0415fe7` |
| 1.1.0 | 2026-12-12 | 工作区导出 / 导入 | `16dbc58` |
| 1.0.0 | 2026-12-04 | 迁移器首版 | `cfa23ba` |

查看本机版本：

```bash
cd cocodux-DSHPurge && git describe --tags --always
```
