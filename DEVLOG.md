# DEVLOG · moonsting

> 这份日志是**验收材料**,不是给自己看的草稿。官方 4×25% 里有 25% 是「可解释性:开发历程 + AI 工具使用方式 + 对开源工作的借鉴取舍」。
> 规则:每天一条,当天写完;AI 出的错必须留痕(错在哪、怎么发现、怎么改);不要事后补写——补写的痕迹很明显。

## 记录格式

```
### D<n> · <日期> · <一句话主题>

**今日目标**
**实际完成**
**AI 产出与错误**(表格:生成了什么 / 错在哪 / 怎么发现 / 怎么改)
**踩到的坑**(现象 → 根因 → 结论)
**关键决策**
**明天**
```

---

### D0 · 11/16 · 立项与申报

**今日目标**
- 提交申报;建仓库;把"批次 + 二分归因 + 跨后端差分"三个决策先写死

**实际完成**
- 申报书 v0.1;仓库骨架

**AI 产出与错误**
| AI 生成了什么 | 错在哪 | 怎么发现的 | 最终怎么改 |
|---|---|---|---|
| 初版架构图 | 把覆盖率当成"逐输入可得" | 读 `moon coverage` 文档发现产物是进程退出时落盘 | 改为批次粒度 + 二分归因 |

**关键决策**
- 不做 fork-per-input(Windows);不做编译器插桩(不稳);分发走 `moonx`(不改 moon)

---

### D1 · 11/17 · 十个包跑通，48 个测试全绿

**今日目标**
- 把"能跑的最小闭环"落地：变异 → 执行 → 判定 → 收语料 → 最小化 → 报告

**实际完成**
- 10 个包 / 2,632 行实现 + 464 行测试：`core` `mutate` `corpus` `cov` `shrink` `targets` `engine` `report` `api` `cli`
- 三个内置 target：`json.lite`（metamorphic）、`csv.lite`（smoke）、`varint`（差分对）
- 实测在 `wasm-gc` 200k exec/s、`js` 62k exec/s
- 同 seed 下两个后端的 JSONL **逐字节相同**（含 finding 的 exec 序号）
- `moon check --deny-warn` 干净、`moon test` 48/48

**AI 产出与错误**
| AI 生成了什么 | 错在哪 | 怎么发现的 | 最终怎么改 |
|---|---|---|---|
| 跨包构造枚举 `@core.Oracle::Same` | 报 "Cannot create values of the read-only type" | 编译器错误码 4036 | 查 core 源码的 `pub(all) enum` 用法；`pub enum` 默认只读，构造需显式开放 |
| `fn Session::loop(...)` | `loop` 是关键字，整段解析失败并连带十几个假错误 | 错误里出现 "unexpected token `loop`" | 改名 `drive`；同理 `let test = ...` 改 `generated` |
| `if x & 0x80 == 0` | `&` 与 `==` 优先级歧义，被当成 `x & (0x80 == 0)` | 错误提示 "ambiguous_precedence" | 加括号 |
| 用 PowerShell `Set-Content` 改源码 | 写入 UTF-8 BOM，`moon.pkg` 直接词法错误；`Get-Content/Set-Content` 往返把中文注释变成 `鈥?` | 报错位置在文件 0..3 字节；grep 非 ASCII 发现 4 行乱码 | 源码一律用编辑器/写入工具，绝不走 shell 文本管道；BOM 用 .NET 无 BOM 编码批量清掉 |
| JSON 的 metamorphic oracle | 比较完整输出字符串，错误信息里带位置（`@0`→`@1`），于是报出 9 条假阳性 | 读 finding 详情发现全是"位置变了" | 只比较"接受/拒绝"；假阳性归零，这个教训写进 `docs/findings.md` |
| CLI 参数解析 | 假定 `argv[1]` 是子命令 | `--target js` 下 node 把脚本路径放在 `argv[1]`，直接报 "unknown command: cli.js" | 改成按名字定位子命令（`is_command` 扫描），两个后端都正确 |

**踩到的坑**
- **本机没有 C 编译器**：`moon` 的 native target 要求 MSVC 或 clang-cl，`moon add` 也因沙箱无法写 `~/.moon/registry`。→ 结论：v0.1 只能在 wasm-gc / js 上验证；native 专属代码（进程池）不在本轮范围内，但**必须在文档里写清楚**，不能留假接口。
- **`_test.mbt` 放在可执行包里会被弃用**，而 `test-import` 语法在这个版本里没找到可用写法。→ 结论：加了一个 `api` 包（对外入口，本来也该有），把端到端测试放进去；`report` 因此不需要为了测试去依赖 `targets`。
- **桶反馈会饱和**：json 用例 10 万次执行只积累 254 个桶。→ 结论：这是形状反馈的固有上限，不是 bug；真解是把 `cov/EdgeSet` 接到引擎上。

**关键决策**
- 反馈信号选"输出形状"而不是等编译器插桩：零依赖、跨后端一致、立刻可用；代价写进文档。
- 执行器是进程内直调，不假装有隔离；panic 会终止整轮，这一点写进 README 的"状态"表。
- 差分 oracle 用"同后端双实现"而不是"跨后端"：一次进程只能一个后端；跨后端改由 `--json` + `diff` 承担，并已用逐字节一致验证前提成立。
- ddmin 探测次数上限 2000：宁可少缩一点，也不能让一个慢 oracle 把 fuzz 卡死。

**明天**
- 接覆盖率：在 `moon test --enable-coverage` 下驱动 fuzz，用 `EdgeSet` 增量替换形状反馈
- `--corpus-dir` 持久化（需要先确认 wasm-gc 下有没有可用的文件 API）
- 给 `varint` 的真实 bug 提一个 issue/PR 形态的说明，作为"工具 → 真实收益"的证据链

---

### D2 · 11/17 晚 · 定名 moonsting，补上"能续跑"

**今日目标**
- 项目改名 `moonsting` 并在新仓库里落地；补一个不用文件系统也能续跑语料的能力

**实际完成**
- 全量改名：`moonsting` 目录 + `moon.mod` + 10 个 `moon.pkg` 的导入前缀 + 全部文档/CLI 文案；48 个测试仍全绿
- `--dump-corpus`（把最终语料按 hex 行打到 stdout）与 `--seed-input HEX`（可重复，喂回上一轮的语料）
- `core.trim_end`：报告字符串自带换行，`println` 又加一个，输出里出现过空行
- `script/set-user.sh`：发布前把模块名一次性改成 `<用户名>/moonsting`
- `LICENSE` / `.gitignore` / git 初始化 + 首个提交
- 追加：`decimal` 自检 target（第四种 oracle 风格：body 自己给诊断，oracle 只拒绝 `roundtrip:`）、`--fail-on-finding`（有 finding 就非零退出，给 CI 用）；测试 48 → 53

**AI 产出与错误**
| AI 生成了什么 | 错在哪 | 怎么发现的 | 最终怎么改 |
|---|---|---|---|
| 直接改 `engine/session.mbt` | `edit` 报 old_string 不存在 | `moon fmt` 已经改过格式（`Int`→`Int32`），而且上一轮把 `loop` 改名成了 `drive` | 先 `read` 当前文件再改；结论：**格式化之后的文件不能凭记忆编辑** |
| 改名后只改了代码 | help 文案里还写着 `fuzz run`，用户看到的命令和真实命令对不上 | 跑 `list` 看输出 | 改名必须同时扫文档和 CLI 字符串，不只是 import |
| `println(summary)` | 输出里多一个空行（报告字符串自己以 `\n` 结尾） | 肉眼看 dump 输出 | 加 `trim_end`，只在打印处裁剪 |
| 用 PowerShell 的相对路径调 `[IO.File]` | 报路径不存在 | 异常里显示的是 workspace 根而不是 `moonsting/` | .NET API 不认 PowerShell 的 location，必须用 `$PWD` 拼绝对路径（这个坑第二轮已经踩过一次） |

**关键决策**
- 模块名先写裸 `moonsting`：本地开发、导入、测试都够用；发布前用脚本改成 `<用户名>/moonsting`。理由是现在还不知道 mooncakes 用户名，猜一个会让 10 个文件再改一次。
- 语料持久化用"导出 hex 行 + 命令行喂回"，而不是等文件 API：`> corpus.txt` 与 `--seed-input` 现在就可用，等文件 API 到位后两者可以并存。

**明天**
- 覆盖率接线（`EdgeSet` 接进 engine，替换 `Buckets`）
- 进程池（需要 native 编译环境；或确认 `js` 的 `child_process` 路线）

---

### D3 · 11/17 下午 · 装上 MSVC，三个后端跑出同一份结果

**今日目标**
- 装 MSVC Build Tools，解锁 `--target native`；验证后把文档里的"未验证"改写

**实际完成**
- `winget install Microsoft.VisualStudio.2022.BuildTools --override "--quiet --wait --add Microsoft.VisualStudio.Workload.VCTools --includeRecommended"`，后台跑约 27 分钟、3.6 GB，落地 `cl.exe 14.44.35207`
- `moon build --target native` 通过；`moon test --target native` 53/53 通过
- 三后端（wasm-gc / js / native）同 seed、同执行数：JSONL 逐字节相同，语料 52 entries / 51 buckets / 46 novel 完全一致
- 性能：native release 191,938 exec/s、native debug 40,225、wasm-gc 201,207、js 61,919
- `script/install-msvc.ps1` 固化了安装命令（可重跑、可交给别人）

**AI 产出与错误**
| AI 生成了什么 | 错在哪 | 怎么发现的 | 最终怎么改 |
|---|---|---|---|
| 用 `Invoke-WebRequest` 探 `aka.ms` 判断能否下载 | 连接被重置，于是先得出"机器没有外网"的结论 | 之后 winget 能正常 search/install，说明只是 PowerShell 的 .NET 栈被拦 | 区分"shell 没有出口"与"机器没有网络"：换一个客户端（winget/WinINet）再测一次 |
| 直接跑 `winget install` | 退出码 -1978335231，看起来像 winget 坏了 | 放宽文件沙箱后 `winget --version` 立刻正常 | 先单测工具本身可用性，再判断是环境问题还是工具问题 |
| 装完后没验证就说"应该可以了" | 「应该」不是证据 | `moon build --target native` 一次通过才写进文档 | 文档里的每个 ✅ 后面都要有一条能重跑的命令 |

**关键决策**
- 用 winget + VCTools 工作负载，而不是单独装 clang-cl：moon 在 Windows 上要的是 MSVC 工具链 + Windows SDK，缺一个都链接不了。
- 装完先跑三后端一致性，再更新文档：native 只是"能编译"不算数，跑出同样的 3 条 finding 才算。

**明天**
- 进程池：native 已就绪，`--jobs N` + 崩溃后二分定位可以动工了

---

### D4 · 11/17 晚 · 进程隔离落地，二分被证明是多余的

**今日目标**
- 让 panic 不再带走整轮 fuzz，并且能指出"是第几个输入打死的"

**实际完成**
- 新包 `proc`（native 专用，其他后端 stub）：`fopen/fwrite/fgetc/fflush/system` 的 libc 绑定 + 流式写句柄
- `engine/isolated.mbt`：父进程保留语料与调度，子进程执行批次（默认 512）
- `worker` 子命令：读 hex 批次，**每执行一条写一行并 flush**
- `--isolate` / `--batch-size`；`targets/boom.mbt`（遇 `0xDE` 就 abort）专门验证崩溃路径
- 实测：`boom` 在 3000 次执行里报出 `[crash] de63 (2B)`，`input 247 of 512`，fuzz 继续跑完
- 测试 53 → 61（native）/ 53（wasm-gc），`--deny-warn` 干净

**AI 产出与错误**
| AI 生成了什么 | 错在哪 | 怎么发现的 | 最终怎么改 |
|---|---|---|---|
| 直接 `system("exe 参数...")` | 子进程根本没起来（退出码 1），父进程把每个批次都当成"第 0 条崩溃"，20k 次执行跑了 3 分钟 | 加 `MOONSTING_DEBUG` 打印命令，手工复现 | 先定位是"命令没执行"而不是"target 崩了"：空结果 ≠ 崩溃，必须先确认 spawn 成功 |
| 用 argv[0] 当可执行文件路径 | `self_exe(args)` 收到的是子命令之后的参数，永远返回空 → 悄悄退回进程内执行，隔离形同虚设 | 3000 次执行只用了 90ms，快得不像起了进程 | 把 exe 从 `main` 一路传给 `cmd_run`；教训：**降级路径必须留痕**，否则功能没生效也看不出来 |
| 用绝对路径传 exe 和临时文件 | 路径里有 `文档`（中文），`system()` 经 `cmd.exe` 的 ANSI 代码页解码后找不到文件 | 单独测试 ASCII 路径 vs Unicode 路径，退出码 0 vs 1 | 传相对 cwd 的路径（`_build/...` 全是 ASCII）；临时文件也改到 cwd 下 |
| 给每个参数都加引号 | `cmd.exe` 的 `/C` 引号剥离规则把参数切错，命令依然失败 | 四种引号组合逐一试 | 只在含空格时加引号（`@proc.arg`） |
| 批次里有空输入 | 空行在 hex 批次格式里消失，回读少一行 → 父进程判定"第 N 条崩溃"，其实是格式问题 | finding 说 `input 480 of 512`，但退出码是 0 | 组批次时跳过空输入；**退出码 0 + 行数不足**这个组合本身就是可疑信号 |

**踩到的坑**
- `LNK1104: 无法打开 cli.exe`：上一轮挂起的 cli 进程还占着文件。结论：跑 native 迭代前先确认没有残留进程。
- `moon check` 不重建 exe；改完代码直接跑旧 exe 会得到旧行为。结论：调试打印前先 `moon build`。

**关键决策**
- **不做二分**：逐行 flush 之后，"结果文件有几行"就是崩溃索引。二分是更慢地求同一个数字，省掉它同时省掉一整块代码。
- 临时文件放 cwd 而不是 `%TEMP%`：沙箱/受限令牌下绝对路径写入可能失败，而父进程与子进程唯一 guaranteed 共享的就是 cwd。
- 隔离模式不做 shrink：最小化要对每个候选只跑一条输入，那就必须每次都起进程，成本压不住。先诚实标注，不假装有。

**明天**
- `--jobs N`（Windows `start /b`、POSIX `&`），finding 跨进程按形状合并
- 隔离模式的最小化：把 ddmin 的每一批候选塞进一个 worker，而不是一次一条

---

### D5 · 11/17 深夜 · 隔离模式的最小化：把"提问"打包

**今日目标**
- 补上隔离模式唯一的功能缺口：finding 能缩到最小

**实际完成**
- `shrink/ddmin_batched`：谓词接受"一整轮候选"，返回每个候选的布尔值（一轮 = 一次 spawn）
- `engine/isolated_shrink`：`probe` 把一轮候选分类成 0/1/2（接受/违例/崩溃），崩溃后从 k+1 重提交；`shrunk` 用它做 ddmin，`--no-shrink` 可关
- 效果：同样 3000 次执行，finding 从 **956 字节**变成 **5 字节**；耗时从 1.1s 变成 30.4s
- 测试 61 → 65（native）/ 53 → 57（wasm-gc）

**AI 产出与错误**
| AI 生成了什么 | 错在哪 | 怎么发现的 | 最终怎么改 |
|---|---|---|---|
| 直接用现有的 `ddmin` + 每条候选起一个进程 | 估算一下就知道没戏：几百次 probe × 200ms | 先算账再动手 | 改成"一轮一次 spawn"的 `ddmin_batched` |
| 第一版 `probe` 把候选原样塞进批次 | 空候选在 hex 格式里变成空行，回读少一行 → 被当成"崩在第 k 条" → 每次重提交，一轮 32 次无效 spawn，整体卡死两分钟 | 跑 3000 execs 超过 120s，且 `--no-shrink` 只要 1.1s | 空候选不进批次，直接记 0（不 interesting）；spawn 次数上限兜底 |
| 用"是不是坏"当最小化谓词 | 会把一条 mismatch 缩到某个不相干的 crash 上——更小，但是另一个 bug | 写 probe 时意识到状态需要分类 | 状态分 0/1/2，只认与原始 finding 同类的状态 |
| `guard` 当变量名 | `guard` 是关键字，整段解析失败 | 编译错误 | 改名 `spawns` |

**关键决策**
- 默认开 shrink：一条 5 字节的反例比一条 956 字节的有用得多；慢 27 倍是显式的、可以关的代价（`--no-shrink`）。
- 只对前 8 条 finding 做最小化：后面的收益递减，不如把时间花在探索上。
- 隔离模式的最小化只认"同类状态"：这是正确性问题，不是性能问题。

**明天**
- `--jobs N`：同时起 N 个 worker（Windows `start /b`、POSIX `&`），结果按形状合并
- `cov/EdgeSet` 接进 engine，替换形状反馈

---

### D6 · 11/17 深夜 · `--jobs N`：并行不共享内存，只共享文件

**今日目标**
- 一次跑 N 个 worker，把隔离模式的吞吐拉回来

**实际完成**
- `proc/script.mbt`：为每个 job 生成启动脚本（跑 worker、无条件写 done 文件、把退出码写进去），`launch_many` 用**一条** shell 命令把 N 个脚本一起 start
- `engine/parallel.mbt`：一轮 = N 个批次 + N 个脚本 + 轮询 done 文件 + 统一 absorb；轮内共享一个 exec 预算，避免 4 个 worker 各跑满一批把 `--max-execs` 冲爆
- CLI `--jobs N`；推荐值写进 README（`--jobs 4 --batch-size 2048`）
- 实测（20k 次执行、--no-shrink）：串行 2,626 / jobs4 3,888 / jobs8+batch2048 7,380 / jobs8+batch4096 **8,336 exec/s**
- 测试 65 → 67（native）

**AI 产出与错误**
| AI 生成了什么 | 错在哪 | 怎么发现的 | 最终怎么改 |
|---|---|---|---|
| 启动脚本里写 `echo %ERRORLEVEL%> done` | cmd.exe 把 `0>` 解析成"重定向 handle 0"，**什么都不写**，于是每个 job 永远不"完成" | `--jobs 4` 卡满 120 秒；用一个只会写 done 的脚本单独测，三种启动形式全部"成功但没文件" | `>` 前加空格：`echo %ERRORLEVEL% > done`。这是 cmd 的重定向语法，不是我们的 bug |
| 每个 job 单独 `system("start /b ...")` | 每次 ~57ms，4 个 job 光启动就 228ms，把并行收益吃光 | 测了 `start /b` 的返回耗时（57ms vs 脚本 1s，确实是后台），再对比 jobs=1/4 的吞吐 | 拼成一条 `start /b ... & start /b ...`，只付一次 cmd 启动 |
| 对 `spawn_path` 的结果又调了一次 `shell_path` | 路径变成 `.\ .\_build\...`，子进程找不到 | 起不来且没有任何输出 | 只在一处做路径规范化 |
| 每批都用 `max_execs - execs` 算预算 | 4 个 job 各自看到同样的剩余额度，20k 跑成 41k | 输出里 execs 超过上限 | 轮内用一个共享 budget 递减 |

**关键决策**
- 不共享内存：语料与调度留在父进程，候选/结果走文件。代价是 IO，收益是没有锁、没有跨进程内存布局约定（MoonBit 表达不了后者）。
- done 文件而非等待进程：`start /b` 没有句柄，`system()` 阻塞。启动脚本无条件写 done（含崩溃），父进程只认文件出现。
- 批次大小必须跟着 jobs 走：固定成本不变，批越大占比越低。所以 README 给的是"jobs + batch"的组合，而不是单个 jobs 数字。

**明天**
- `cov/EdgeSet` 接进 engine，替换形状反馈（README 里最后一个功能 ❌）
- `--corpus-dir` 持久化：现在只能靠 `--dump-corpus` + `--seed-input` 手工续跑

---

### D7 · 11/17 深夜 · 覆盖率反馈：编译器产物用不了，那就手写插桩

**今日目标**
- 把 `cov/EdgeSet` 接进引擎，让反馈从"输出形状"变成"真的走没走过这条路"

**实际完成**
- 先验证前提：`moon build --target native --enable-coverage` 跑一次，仓库里**没有任何** `moonbit_coverage*` 文件——编译器的覆盖率是测试驱动的，普通二进制不落盘。这条把原计划（读产物）直接否掉
- 改成手写插桩：`cov/recorder.mbt`（全局 hits/seen + `hit`/`reset`/`commit`/`fingerprint`），示例 target `varint`（13 个 id）、`csv`（10 个状态位）已插桩；`json`、`decimal` 故意不插桩，作为回退对照组
- 引擎判据只有一句 `@cov.observed() > 0`：插桩过就用路径指纹，没插桩就回退形状。没有开关、没有配置项
- worker 用指纹当结果签名，所以隔离模式也自动吃到插桩收益（协议没改）
- 效果：`csv` 语料 53 → 94（独立签名 51 → 92），`json` 保持 237 / 231；测试 67 → 72

**AI 产出与错误**
| AI 生成了什么 | 错在哪 | 怎么发现的 | 最终怎么改 |
|---|---|---|---|
| 计划"读 `moon test --enable-coverage` 的产物" | 前提就不成立：普通二进制不留产物；而且不跑 `moon test` 我们也拿不到那批文件 | 实测：带 `--enable-coverage` 构建、跑一次、全仓搜 `moonbit_coverage*`，零命中 | 换成手写插桩；文档里把"编译器产物"从能力表里降级为"服务于 moon test 场景" |
| 新颖性用 `commit()`（"出现过新 id"） | 13 个 id 很快全被覆盖，语料停在 8 条、novelty 2 | 跑 varint 一眼看到语料不再增长 | 改用**路径指纹**（命中集合的哈希），novelty 本质上是"新路径" |
| 指纹实现成滚动混合（`acc ^= h; acc ^= acc>>13`） | 顺序敏感：`{1,2}` 与 `{2,1}` 指纹不同 | 单元测试直接撞出来（两个值不等） | 逐 id 哈希做 XOR（可交换），末尾再做一次雪崩 |
| 全局插桩状态让测试互相污染 | 一个 test 的 hits 漏到下一个 | 第一次跑 recorder 测试就出现期望外计数 | 每个测试开头 `@cov.reset()` / `clear_seen()`，并在注释里写明这是全局状态 |

**关键决策**
- **顺序无关**的指纹：路径是有序的，但顺序噪声（同一个分支集的不同遍历次序）会产生几乎无限的"新路径"，语料会被撑爆。牺牲一点精度换可用的信号，这是 fuzzer 里常见的取舍。
- **不强制用户插桩**：没有 `@cov.hit` 的 target 照常工作，只是反馈弱一些。工具的门槛必须是"能跑"，不是"先改你的代码"。
- 只插桩两个 target、留两个不插桩：两种模式都得在演示集里跑一遍，否则回退路径迟早烂掉。

**明天**
- `--corpus-dir` 持久化（现在只能 `--dump-corpus` 手工续跑）
- 插桩覆盖率报告：把"哪些 id 一次都没命中"打出来，反过来指导 target 的插桩点

---

### D8 · 11/17 深夜 · 语料落盘：没有 readdir 就用编号

**今日目标**
- 让长跑能中断续跑：`--corpus-dir DIR`

**实际完成**
- `proc/dir.mbt`：`make_dir`（一次 shell 调用）、`file_present`
- `engine/corpus_io.mbt`：`corpus_file`（`corpus-0001.hex` 零填充）、`load_corpus`（按编号探测，遇缺口停）、`save_corpus`（按编号重写）、`concat_seeds`（去重合并）
- `--corpus-dir` / `--corpus-max` 接进 CLI，`--isolate` 与进程内两条路径都吃到（`run_isolated` 增加 seeds 参数）
- 实测：第一次 4,000 次执行 → 90 个文件；第二次加载 90 条、只新增 3 条签名 → 93 个文件。语料单调长
- 测试 72 → 77（native）

**AI 产出与错误**
| AI 生成了什么 | 错在哪 | 怎么发现的 | 最终怎么改 |
|---|---|---|---|
| 想给 `proc` 加 `readdir`（FindFirstFileA + opendir 两套） | 一个功能要写两份平台代码，还得解释 `struct dirent` 的内存布局 | 动手前先算成本 | 换成"编号 + 探测到缺口"，零新 FFI，三后端一致 |
| `save_corpus(session : @engine.Session, …)` 写在 engine 包内 | 包内不能用自己的别名引用自己 | 编译错误 | 改成 `Session` |
| 把 `concat_seeds` 放在 cli 包 | 想给 CLI 加测试，发现主包的 blackbox 测试已被标记为要弃用 | 编译警告（之前见过一次） | 挪进 engine（它本来就是语料逻辑），测试放 engine 的黑盒测试里 |
| 用 `Get-Content`/字符串替换改 README 的表格 | 又把非 ASCII 读成乱码 / 拼出损坏的字符串字面量 | 一眼看到 `\n",` 出现在源码里 | 文档用编辑工具改，源码优先整段重写而不是替换片段 |

**关键决策**
- **编号而不是哈希命名**：哈希命名需要 readdir 才能枚举，编号命名只需要"下一个叫什么"。同一个功能，少一套平台绑定。
- **遇缺口截断、写入不收缩**：让文件布局可手工修复，也让语料单调增长。
- `--corpus-max` 是硬需求而不是优化：编号方案下语料上限 = 文件数上限。

**明天**
- 插桩覆盖率报告（哪些 id 从未命中）
- 把 `--corpus-dir` 加进验收材料里的"可复现"演示：同一目录跑两次，第二次的 novelty 明显下降，这本身就是反馈在起作用的证据

---

### D9 · 11/18 · 三个新 target：两种往返、一个双实现

**今日目标**
- 把 target 面从 5 个扩到 8 个，每个都带插桩和真 oracle

**实际完成**
- `base64`：严格 RFC 4648 解码 + 重编码，`encode(decode(x)) == x` 作为判据（覆盖"能解但非规范"）
- `tlv`：`[type][len][payload]` 记录流，`serialize(parse(x)) == x`（覆盖长度算术、截断、终止符位置）
- `utf8`：**两个结构不同的验证器**做差分——状态机版（数欠几个续字节 + 首续字节上下界）vs 码点版（显式查 overlong / 代理区 / U+10FFFF）
- 三个都插桩（600/700/800 号段），catalog 注册，5 万次执行：base64 4 签名 0 finding、tlv 10 签名 0 finding、utf8 220 签名 0 finding
- 测试 77 → 84

**AI 产出与错误**
| AI 生成了什么 | 错在哪 | 怎么发现的 | 最终怎么改 |
|---|---|---|---|
| base64 里写 `acc & ((1<<bits)-1) != 0` | `&` 与 `!=` 优先级歧义，被解析成 `acc & (... != 0)` | 编译期 ambiguous_precedence | 加括号 |
| 三个新文件都写了一个 `bytes_to_text` | 与 `decimal.mbt` 里的同名函数冲突 | 编译错误 | base64 改名 `b64_text`；另两个直接用 `@core.hex_all` |
| utf8 第一版想直接抄 Höhrmann 的 256 项 DFA 表 | 表太大、写错一项就是隐性 bug | 估算了一下：手抄 9×256 表不可验收 | 改成"计数 + 首续字节边界"，与码点版仍然结构不同（一个不构造码点，一个构造） |
| 没有测试就很难判断两个验证器到底对不对 | 差分只能证明"一致"，不能证明"正确" | 写 catalog 前先想要不要写规范测试 | 补了 9 条非法向量（overlong、代理区、U+10FFFF 上界、截断）和 8 条合法向量，两个实现都要过 |

**关键决策**
- **往返优先于差分**（base64、tlv）：能定义"还原"的目标不需要第二个实现，一条性质就够了。
- **差分留给不可往返的东西**（utf8 的判定没有"还原"概念）：这时才值得写第二遍。
- 两个验证器都插桩、都用同一套 id 段（800+）：分差分的输入会让两个实现的 hit 集合混在一起，但这正是"程序整体走了哪些分支"的定义。

**明天**
- 插桩覆盖率报告：把从未命中的 id 列出来
- base64 的结构化变异器（按字母表生成），现在它只有 4 个签名，反馈在说"随机到不了这里"

---

### D10 · 11/18 · 两个编解码 target：把"规范形式"变成可执行的性质

**今日目标**
- 再补两个 target，且要能示范"严格拒绝非规范输入"这一整类正确性要求

**实际完成**
- `urlenc`：`encodeURIComponent` 契约。解码器拒绝三类非规范：小写 hex、`%XX` 解出未保留字符（`%41`）、字面量保留字符（`/`、空格）。判定 = 解码再编码逐字节等于输入
- `protobuf`：wire format。解析器拒绝非最小 varint、字段号 0、组类型 3/4、未知 wire type、截断的长度；判定 = `serialize(parse(x)) == x`
- 两者都插桩（900/920 号段），5 万次执行各 0 finding，签名 20 / 163
- 测试 84 → 89

**AI 产出与错误**
| AI 生成了什么 | 错在哪 | 怎么发现的 | 最终怎么改 |
|---|---|---|---|
| urlenc 第一版把解码器写"宽容"（小写 hex、`%41` 都接受） | 往返性质对宽容解码器必然失败——它会给每个 `%41` 报一条 finding，而那是**设计出来的**噪声，不是 bug | 写完 encode/decode 一对，用 `%41` 手工推演了一遍 | 解码器改严格：不接受非规范形式。宽容 + 往返 = 假阳性 |
| protobuf 解析时只存 payload，不存 varint 的原始字节 | wire 0 的值重新编码后可能与原文不同，而"不同"正是要检测的东西——但如果解析器已经重编码过，检测就失效 | 写 `pb_serialize` 时意识到：比较的必须是**原字节** | 保留 payload 原样（wire 0 也保留 varint 字节），规范化检查放到解析期（拒绝非最小 varint） |
| 一开始想在 protobuf 里支持 group（wire 3/4） | group 是已废弃特性，实现它要维护嵌套栈，与"往返"这个目标无关 | 估算成本 | 显式拒绝，并写进注释：不支持的显式失败，好过半支持 |

**关键决策**
- **严格性是可执行的性质**：`encode(decode(x)) == x` 这句话只有在解码器拒绝一切非规范形式时才成立。宽容解码器 + 往返性质 = 每个非规范输入都变成 finding。所以"要不要严格"不是风格问题，而是这条 oracle 能不能用的前提。
- **原字节优先**：往返比较的对象必须是输入的字节，所以解析结果要保留原始编码，而不是解析后重新编码的形态。
- 拒绝不支持的构造（group）而不是半实现它：fuzz 目标的价值在于判定明确，含糊比缺失更糟。

**明天**
- 插桩覆盖率报告（从未命中的 id → 指导插桩点）
- 结构化变异器：按字母表/按 wire type 生成，而不是纯字节变异

---

### D11 · 11/18 · RLE/bit-packing：往返不够，还要"宽度纪律"

**今日目标**
- 补 Parquet/ORC 的 RLE + bit-packing 编码，且要示范"字节往返之外"的校验

**实际完成**
- `rle`：固定 5 bit 宽度。头是 varint（LSB=0 → RLE 计数/值；LSB=1 → bit-packed 组数），每组 8 个值 × 5 bit = 5 字节，LSB first 跨字节
- 两条性质一起判：字节往返 `serialize(parse(x)) == x`，**外加宽度纪律**——RLE 值必须 < 32，bit-packed 必须正好 `groups*5` 字节、计数不能为 0
- 5 万次执行：0 finding，32 个签名；混合流 `02 03 | 03 01 02 03 04 05` 解出 9 个值
- 测试 89 → 94

**AI 产出与错误**
| AI 生成了什么 | 错在哪 | 怎么发现的 | 最终怎么改 |
|---|---|---|---|
| 只做字节往返 | 一个"保留 payload 原样"的解析器能完美通过字节往返，却什么都没校验——那样这个 target 就是自欺 | 写完 parse/serialize 后自问"它到底拒绝了什么" | 加宽度纪律：值 < 32、payload 长度必须精确。这两条是往返看不出来的 |
| 测试里写 `[b"\x01", b"\x00", …]` | 数组元素是 `Bytes` 不是 `Byte`，整排类型错误 | 编译器报了 20 条类型不匹配 | 用 `@core.array_of(b"\x01\x00…")` |
| 一开始想按 Parquet 全功能（任意 bit width + 多块） | 任意宽度要做位对齐、末组填充位、跨块边界，工作量翻倍而演示价值不变 | 估算 | 固定 5 bit：仍有跨字节位运算，但舍掉末组填充位的复杂度 |

**关键决策**
- **往返只能证明"没改坏"，不能证明"校验过"**。所以每个编解码 target 都配一条结构性校验：protobuf 拒绝非最小 varint，rle 拒绝越界值和错误长度。
- 固定宽度不是偷懒：随机输入在任意宽度下几乎都是"长度不匹配"的拒绝，反馈会退化成常数；固定 5 bit 让 bit-unpacking 这条路径真的可达。

**明天**
- 插桩覆盖率报告
- 结构化变异器：RLE 的头/计数、protobuf 的 wire type、urlenc 的 `%XX` 都适合按结构生成

---

### D12 · 11/18 · 结构化变异：按输入形状分派，不按 target 名字

**今日目标**
- 让变异"知道"输入大概是什么格式，从而保持合法、把战斗推进到语义层

**实际完成**
- `mutate/structured.mbt`：`detect`（JSON / base64 / 百分号编码 / CSV / 其它）+ 四个定向变异器 + 一个通用长度 ±1
- `Mutator::structured` 替换原来的 `structural`：JSON 走 token 级（数字换边界值、字符串体重写并转义、复制/删除 token），base64 走字母表与填充，urlenc 走转义，CSV 沿用原引号编辑，其余做长度 poke
- 删掉了被取代的 `looks_json` / `json_edit` / `quoted_spans`（约 130 行死代码）
- 度量：JSON 种子变异 300 次，**199 次仍结构合法（66%）**；base64 变异 100 次全部留在字母表内
- 测试 94 → 98

**AI 产出与错误**
| AI 生成了什么 | 错在哪 | 怎么发现的 | 最终怎么改 |
|---|---|---|---|
| 新文件里又写了一个 `first_significant` | 与 `ops.mbt` 里的同名函数冲突 | 编译 | 改名 `first_non_ws` |
| 直接调 `take_token(rng, dict)` | 那是 `Mutator` 的方法，不是自由函数 | 编译 | 加 `take_from(rng, dict)` |
| 用 `==` 比较 `Shape` 枚举 | 枚举没实现 Eq | 测试编译失败 | 加 `Shape::label()`，比较字符串 |
| 拿"语料条数"当结构化变异的证据 | 跑完扫描发现 10 个 target 的数字几乎没变（base64 仍 4 个签名） | 对比前后两轮扫描 | 改成直接度量"变异体是否仍合法"：199/300。语料条数受插桩粒度限制，证明不了这件事 |

**关键决策**
- **按输入形状分派，而不是按 target 名字**：变异器只拿到字节，不该也不可能有 target 元信息。嗅探错了的代价只是一轮普通 havoc。
- **度量要选对**：语料条数衡量的是"探索到多少条路径"，而结构化变异要证明的是"变异体仍然是合法文档"。用错指标会得出"没效果"的错误结论。
- 66% 不是缺陷：token 级删除必然能删出 `{"a":}`。要更高就得写真正的语法修复器，那是另一个项目。

**明天**
- 插桩覆盖率报告（从未命中的 id）
- 让 `json_mutate` 在删除后做一次最小修复（删值时连它的 key 一起删），把 66% 往 85% 推






---

### D13 · 11/18 · 两步：语义删除，然后是插桩报告（附两次度量教训）

**今日目标**
- 把结构化变异的合法率从 66% 推到 85% 以上
- 加上 `--cov-report`：列出命中的 id 段，以及"声明了但从没命中"的空洞

**实际完成**
- JSON 变异改成"按成员"操作：复制整对 `"k":v`（对象）或整个元素（数组），删除时连 key、冒号和一侧逗号一起删
- 合法率（严格检查器）：**46% → 99%（297/300）**
- `--cov-report`：`coverage : 16 ids hit (920-934, 941)` / `gaps : 935-940 (...)`；未插桩的 target 输出 `none (target is not instrumented)`
- 测试 98 → 102

**两次度量教训（比代码重要）**

1. **第一次量错了指标**：用"语料条数"看结构化变异有没有用，结论是"没用"（base64 仍 4 个签名）。换成"变异体是否仍然合法"才看到真实收益。
2. **第二次写错了检查器**：第一版 `balanced()` 只数括号和引号配平，于是 `{"a":}` 被算成合法，得出 66%。补上"冒号/逗号后面必须跟值起始"之后，同一份代码只有 46%——**修复之前我其实是 46%，不是 66%**。指标偏软会把 bug 藏起来，也会把功劳算错。

**踩到的坑**
- 覆盖率报告一开始一直显示 none：因为引擎改用指纹后不再调用 `commit()`，全局的 `seen_` 永远是空的。补一行 `ignore(@cov.commit())` 就好了。
- `gaps` 会把"从未分配的 id"也算成空洞（protobuf 从 934 跳到 940）。文案因此改成"在观测跨度内从未命中：可能是没人走到的分支，也可能是从未分配的号段"，不假装精确。
- 隔离模式下报告也是 none：父进程不执行 target，`seen_` 在子进程里。这一条写进限制，不掩饰。

**关键决策**
- 删除以"成员"为单位，而不是以"token"为单位：这是 46% → 99% 的全部原因。语法单位选错，后面怎么调都是徒劳。
- 报告宁可承认近似，也不假装精确：id 是人工分配的，"空洞"的语义天然是模糊的。
---

### D14 · 11/18 · 隔离模式也能出插桩报告

**今日目标**
- 补上最后一个功能盲区：`--cov-report` 在 `--isolate` 下显示 `none`

**实际完成**
- worker 在批次结果末尾追加一行 `S<TAB>600,601,...`（本进程命中过的 id）；父进程在 fold 时把它并进自己的集合
- `cov.merge_seen` / `encode_ids` / `decode_ids`；`absorb` 与 `probe` 都识别 `S` 行（probe 只合并、不当成候选结果）
- 实测两模式一致：`csv` 都是 `10 ids hit (200, 202-210)`；`protobuf` 分别是 16 / 15（批次调度与逐条调度不同，覆盖集合自然略有差异）
- 测试 102 → 104

**踩到的坑**
| 现象 | 根因 | 修法 |
|---|---|---|
| 加了 S 行后报告仍是 none | worker 里从不调用 `commit()`——它只用 `fingerprint()` 判新颖性，累加集合一直是空的 | worker 里补 `ignore(@cov.commit())` |
| 补了 commit 仍是 none | 父进程的 fold 循环写成 `while k < results.length() && k < batch.length()`，而 S 行正好在索引 `batch.length()` 上，**被循环条件挡在门外** | 循环改为遍历全部结果，只对索引行做边界检查 |
| 担心 S 行会被当成"第 N 个输入的结果" | `int_of("S")` 返回 0，会把 S 行当成 index 0 的重复结果 | 先判 `parts[0] == "S"` 再分支 |

**关键决策**
- **整批只带一行覆盖数据**，而不是每条输入都带：报告要的是并集，逐条传输把文件体积放大几十倍而信息量不变。
- 崩溃时 worker 来不及写 S 行，父进程因此失去这一批的覆盖信息——这是可接受的：崩溃本身已经是最重要的信号。
---

### D15 · 11/18 · 两个表格 target：严格 CSV 与 ARFF

**今日目标**
- 把 target 面从 10 个补到 12 个：一个给 `csv` 配上真正的 oracle，一个覆盖 Weka 的 ARFF

**实际完成**
- `csvstrict`：`serialize(parse(x)) == x`。严格规则：只允许 LF、只在必要时加引号（`"a"` 被拒绝而 `"a,b"` 可以）、引号内 `""` 转义、引号后只能跟 `,`/LF/EOF、不允许空尾行
- `arff`：没有值得逐字节还原的规范形式，所以换了个性质——**追加一行注释不得改变摘要**（`summary(x) == summary(x + "\n% moonsting comment\n")`）。这条不需要写 emitter，却能抓住"注释只在行首才生效""数据行吞掉尾随注释"这类 bug
- 5 万次执行：两个都是 0 finding，签名 53 / 41
- 测试 104 → 110（native）/ 85 → 91（wasm-gc）

**AI 产出与错误**
| AI 生成了什么 | 错在哪 | 怎么发现的 | 最终怎么改 |
|---|---|---|---|
| 严格 CSV 的引号分支 | 引号字段已经把自己 push 进 `cells`，紧跟的 `,` 又 push 了一个空 cell，`"a,b",c` 被解析成 3 列 | 单元测试直接失败：`roundtrip:22612c62222c2c630a` | 加 `committed` 标记，分隔符与 EOF 都不再重复 push |
| 同一处的 EOF 分支 | 以引号字段结尾的行**整行丢失**（`committed` 让 EOF 分支跳过 push） | fuzz 报 `input=22222222` 且 `roundtrip:` 是空串——说明解析出 0 行 | EOF 时若 `committed` 则直接提交整行 |
| 空文档的往返比较 | 空输入被要求等于一个换行 | fuzz 第一条 finding 就是空输入 | 比较规则改成"等于输入，或等于输入加一个换行"，不再推算长度 |
| ARFF 的 oracle 签名 | 写成 `(Bytes) -> String`，而 `Oracle::Custom` 要 `(Bytes, String) -> String` | 编译错误 | 直接拿 `output` 当"之前的摘要"用，省一次重算 |

**关键决策**
- **不是所有格式都适合往返**：ARFF 的注释、空白、属性顺序都自由，逐字节还原是伪目标。换成"注释不影响摘要"这种不变量，成本低、语义清楚。
- **严格性决定 oracle 能不能用**：宽容的 CSV 解析器 + 往返性质 = 每个带多余引号的输入都变成 finding。和 urlenc 那条一样：先定严格，再谈往返。
- 两个 bug 都是**单元测试与 fuzz 各抓到一个**：前者抓"3 列"，后者抓"0 行"。这也说明为什么两者都要有。
---

### D16 · 11/18 · CI 扩到三平台 + native job（以及一次"假修复"）

**今日目标**
- 让 CI 覆盖 Windows 与 native 后端，把"本机通过"变成"每台机器都通过"

**实际完成**
- `.github/workflows/ci.yml` 拆成两个 job：
  - `test`：ubuntu / macos / **windows** × wasm-gc + js（纯逻辑，无 C 工具链）
  - `native`：ubuntu / macos × `check --deny-warn` + 110 个测试 + **隔离冒烟**（跑一次 `--isolate`，崩了 CI 就红）
- 最新一轮 5 个 job 全绿：windows 50s、macos 30s、ubuntu 13s、native ubuntu 17s、native macos 34s
- Windows native 仍留在本机验证（需要 MSVC），理由写在 workflow 注释里

**两次失败，一次假修复**

| 现象 | 根因 | 修法 |
|---|---|---|
| ubuntu / macos 的 native job 都挂在 `proc: system returns the exit code of a failing command` | 测试里写死了 `cmd /c exit 0`——那是 Windows 的 shell | 按 `is_windows()` 分支；POSIX 用绝对路径 `/usr/bin/true`、`/usr/bin/false`（裸 `true` 在 macOS runner 上返回 127 = command not found，32512 = 127<<8） |
| 我以为修好了，CI 仍然红 | 那次 commit 的字符串替换**根本没匹配**（`moon fmt` 改过缩进），git 说 "nothing to commit" 我却在下一次提交里写了"platform aware" | 用编辑工具改，改完 `git diff` 确认；CI 日志里同一行原样报错才暴露 |

**关键决策**
- **隔离要有冒烟测试，而不是只靠本机演示**：`--isolate` 只在 native 存在，一旦坏了没有任何测试会发现；CI 里跑一次 2000 次的 `--isolate` 就是它的门禁。
- **Windows native 不进 CI 是显式决定**：GitHub 的 windows runner 有 MSVC，但第一次就让三平台 native 全绿的风险不划算；本机 110 个测试是证据，文档里写清楚哪部分是 CI 覆盖、哪部分是本机覆盖。
- macOS runner 有容量排队问题（出现过 `job was not acquired by runner`），这属于基础设施，不是代码；真出现时重跑即可，不为了它把 job 设为 continue-on-error（那会把真实的 macOS 失败也吞掉）。
---

### D17 · 11/18 · 结项开发：protobuf 字段级变异、插桩语义、3 个新 target

**今日目标**
- 按申报书第九节的四项承诺收尾：字段级变异、插桩报告语义、补 3 个 target（13→16）、保持 CI 绿

**实际完成**
- `mutate/proto.mbt`：解析 protobuf 顶层字段，做复制/删除字段、追加 `\x80\x00`（非最小 varint）、损坏 payload 末字节、翻转 wire type、改字段号五类变异；`looks_protobuf` 要求至少两个字段，避免误判
- 插桩语义：`@cov.declare_ids(...)` 声明每个 target 真正用到的 id；报告从"空洞"升级为"**N of M declared branches never taken**"，并能警告"命中了未声明的 id"
- 三个新 target：`fixed`（定宽表格，往返）、`ini`（注释不变性）、`props`（properties，往返 + 转义规范化）
- 规模：13 → 16 个 target（15 个带 oracle）、7,664 行实现 + 1,369 行测试、124/105/105 测试

**fuzzer 抓到了我自己写的 target**
`rle` 在 20,000 次执行时崩了：`count * RLE_WIDTH` 溢出成负数 → `next` 变负 → 下一次读头越界。隔离模式给出的反例是 `021eefbbffbf256e`，已固化成回归测试。修法不是加 try——是两处：`rle_varint` 入口检查 `0 <= start <= len`，以及用 Int64 算 `count * width` 再和剩余字节比较。

**往返 oracle 抓到的两个"解析太宽容"**
- `fixed`：`widths: 03` 解析成 3，重发成 `3` → 不是规范形式。加"禁止前导零"。
- `props`：`a==` 的值是一个裸 `=`，重发会变成 `\=`。加"值中的裸 `=` 与裸空格一律拒绝"。

两个都是"解析接受、序列化不产出"的典型，正是往返性质存在的理由。

**一个被自己否掉的改动**
试着让"识别出格式时"给结构化变异更高的份额（22% → 40%）。50,000 次执行下 json 237→235、protobuf 150→148 个独立签名，**略差**。原因也说得通：让文档保持合法，等于把字节级变异免费拿到的错误路径让出去。已回滚，并把数字写进注释，免得下次再试一遍。

**关键决策**
- 声明用"精确 id 列表"而不是"区间"：区间会把从未分配的号段算成未到达（`varint` 只用了 300 和 312 两个 id，声明 300..312 就是撒谎）。
- 声明是全局状态，所以 `Session::make` 里先清空再按 case 声明——否则 `--cov-report` 会把别人的分支列成未到达（第一版就是这个症状，报告里出现 119 个"未到达"）。
---

### D18 · 11/20 · 过初审后的补强：合规、使用说明、标准库目标

**背景**：项目通过报名初审，验收按完成度 / 代码质量 / 开源合规性 / 生态相关性四项评估。逐项补：

**开源合规性**
- `LICENSE` 原来是 15 行的"摘要 + 让你自己去 vendor"的占位文件，且版权人是 `<your name>`。换成 **Apache-2.0 全文**（从 apache.org 取的标准文本），版权行落到 `Copyright 2026 QYF795`。
- README 的许可证一节写清了为什么选 Apache-2.0（专利授权、与生态一致、不要求下游开源），并声明**零第三方依赖、无代码复制**——借鉴的四个项目只作为思路来源列在开发历程第 5 节。

**生态相关性**
- 新增 `stdjson` target：直接 fuzz **MoonBit 标准库的 `@json`**。oracle 不是"再写一遍解析器"，而是标准库自洽性：
  - `@json.valid(s)` 与 `@json.parse(s)` 必须一致；
  - `parse` 接受的东西，`stringify` 出来必须还能被 `parse` 接受。
- 结果：**5 万次进程内 + 2 万次隔离，0 finding、无 panic**。这是"标准库扛住了"的证据，而不是"没什么可测的"。
- 这个 target **故意不插桩**：真正有意思的分支在标准库里，我们插不进去；用自己那几个 id 做指纹会把所有文档压成同一个桶（第一版只有 10 条语料 / 3 个桶）。改成输出里带"类型 + 尺寸档"，让引擎走输出形状回退，语料涨到 70 条 / 68 个桶。

**使用说明**
- 新增 `docs/使用指南.md`：安装（mooncakes / 源码）、五分钟上手、五个子命令、`run` 的 21 个参数（含真实默认值）、三种运行模式与吞吐、如何接自己的 target（完整可编译示例）、复现与回归四步、CI 用法、五条 FAQ。
- 参数表的默认值是从 `cli/main.mbt` 里读出来的（seed 0、max-execs 50000、max-input 4096、batch-size 512…），不是凭记忆写的。

**完成度 / 代码质量**
- CI 增加 **dogfood** 步骤：对 `json csvstrict props fixed stdjson` 五个"应当 0 finding"的 target 跑 `--fail-on-finding`。引擎自身的回归（误报、崩溃）会在这里红。
- target 数 16 → 17（16 个带 oracle）。
---

### D19 · 11/20 · TLV 记录级变异，以及它当场抓到的第二个自伤 bug

**今日目标**
- 补上最后一个"承诺过但只有长度 ±1"的缺口

**实际完成**
- `mutate/tlv.mbt`：解析 `[type:1][len:1][payload]` 记录，做八类变异——复制记录、删除记录、长度 ±1、截断 payload、类型归零（变成终止符）、长度设 0xff、两条记录类型互换、追加终止符
- 二进制分派改成链式：`looks_protobuf` → 先 protobuf 字段级；否则先 TLV；解析失败再试另一个；都不行才退回长度字节 ±1
- 测试 131 → 132（新增 5 条 TLV 变异测试 + 1 条回归）

**A/B（50,000 次执行，seed 1）**

| target | 只做长度 ±1 | 字段/记录级 | 差 |
|---|---|---|---|
| `protobuf` | 146 个签名 | **148** | +2 |
| `tlv` | 10 个签名 | 10 | 0 |

TLV 没变，是因为那个 target 只有 10 个插桩 id，早饱和了——这又是一个"指标量不出改动"的例子，和 D12 里语料条数那次同源。protobuf 的 +2 说明字段级变异确实多走了两条路径。

**当场抓到的自伤 bug**

新变异器一跑，`protobuf` target 自己报了 finding：

```
[violation] protobuf  input=9080a4da80253d (7B)
      mismatch:9080a45a3d
```

根因：`pb_parse` 里 `let number = (key_value >> 3).to_int()` —— **先把 Int64 的 tag 窄化成 Int32，再做"字段号必须在 1..2^29-1"的校验**。六个字节的 tag 截断后恰好落进合法范围，于是被接受；序列化时按截断后的字段号重新编码，字节就变了。

这正是这个项目一直在讲的那类 bug：不崩、不报错、只是结果不对。修法是把校验放在 Int64 空间里做完再窄化。反例 `9080a4da80253d` 已固化成回归测试，现在返回 `err`。

**关键决策**
- 记录级变异的收益不在"语料更多"，而在"打得到特定错误类"：长度 ±1、类型归零这类输入，随机字节变异几乎不可能凑出来。
- 链式分派（protobuf → TLV → 长度 poke）比"精确嗅探格式再选"更省事也更稳：两种长度前缀格式本来就难以区分，先试哪个都能产生合法变异。
---

### D20 · 11/20 · 验收清单逐条核对

**做法**：不重写结论，只重跑每条命令、把对不上的数字改掉。清单最容易腐烂的地方不是功能，而是"三个月前写的数字"。

**改了什么**

| 位置 | 原来 | 现在 | 怎么发现的 |
|---|---|---|---|
| `docs/验收.md` §2 | 结构化变异"见 §4 度量" | 指向 README 的「结构化变异」一节 | §4 讲的是度量教训，不是分派表——交叉引用指错了 |
| §2 行序 | 两条 ✅ 排在 ❌ 之后 | ✅ 全在前，❌ 在最后 | 阅读顺序问题 |
| §3.1 表 | 11/18 的 16 行数字 | 11/20 重测（json 231→219、utf8 165→130、protobuf 155→148…） | 逐个 target 重跑 20k |
| §3.4 覆盖 | `gaps : 935-940`（旧格式） | `unreached: 932, 940, 942 (3 of 18 declared branches never taken)` | 声明机制上线后报告格式变了 |
| §5 测试数 | 110 / 91 / 91 | 132 / 113 / 113 | `moon test` 三后端 |
| §6 限制 5 | "空洞是近似的" | "声明过的 id 未命中就是精确的；没声明才近似" | 声明机制已经把这个限制削弱了一半，旧的表述低估了自己 |
| §7 规模 | 7,664 / 1,369 / 24 文件 | 7,945 / 1,479 / 25 文件 | `Measure-Object` |
| `申报书.md` 头 | 11/18、6,598 行、13 个 target | 11/20、7,945 行、17 个 target | 同上 |
| `申报书.md` §7 分表 | 按 11/18 估的行数 | 按包重算（mutate 766→1,137、targets 2,256→3,109） | 逐包统计 |
| `申报书.md` §9 | `[~]` 关键路径单测 | `[x]`（132/113/113） | 已达标 |

**没改的**：§3.2 的吞吐表仍是 11/17 的数（标了日期），因为那是 native release 的测量条件；11/20 的长跑数另列在 findings §5.6，两组数不冲突也不该混在一起。

**教训**：文档里的每个数字都要能追到一条命令。追不到的就删掉，而不是"大概差不多"。
---

### D21 · 11/22 · 长跑饱和实验

**问题**：跑得更久会不会出现新的 bug 类别？

| target | 执行数 | 签名 | finding | 新类别 |
|---|---|---|---|---|
| `varint` | 2,000,000 | 22 | 3 | 无 |
| `utf8` | 2,000,000 | 245 | 0 | — |
| `decimal` | 1,000,000 | 28 | 1 | 无 |

`varint` 的签名从 20k 的 16 个涨到 2M 的 22 个（+37%），finding 仍是同一类：5 字节输入、第 5 个字节推出 32 位。三条的形状完全一致，被去重折成 3 条。

**结论**：这类工具会饱和，而且很快。加执行数和换 oracle/换变异策略相比，前者的边际收益接近零——2M 次换来的 bug 类别增量是 0。写进 `docs/findings.md` §6。

**顺带的一致性修复**：`申报书-提交版.docx/pdf` 是独立生成的（来自 `build_proposal.py`），`.md` 更新后它们还停在 0.2.0 的数字上。这次一并重生成，并核对首页表格（0.4.0 / 7,945 / 1,479 / 132·113·113）。
---

### D22 · 11/22 · 第二个标准库 target：`@bigint`，以及它暴露的两件事

**做了什么**：`stdbigint` target 拿 `BigInt::from_string` / `to_string` 做自洽性检查（打印能解析回同一个值；换基数往返同样），注册成第 18 个 target。

**它当场暴露的两件事**

1. **`from_string` 对非法输入 abort 而不是报错**：`"0x1f"`（radix 10 下的非法文本）和 `"+5"`（前导加号）都会走到 `core/bigint/bigint_default.mbt:1289` 的 abort。签名没有 `raise`，所以"解析失败"只能杀进程。这是契约问题不是我们的 bug，但值得记录：没有错误通道的解析 API 对 host 不友好。
2. **约 4,000 位十进制数上 print/parse 往返会不等**：`inconsistent:print-parse:4087:4095`——一次 fuzz 运行抓到的合法输入（4,095 位，只含 `0` 和 `2`），打印 4,087 位（长度对），重新解析却得到不同的值。target 现在把输入限制在 256 位，这条只记录、不追。

**一处自我更正（重要）**：我一度在 findings 里写"标准库在 1,024 位会 panic"。**那是错的**——panic 来自我自己测试里的 `.unwrap()`：测试用的 LCG 在 Int32 上溢出，产生了带负号的畸形字符串，`parse_bigint` 正确地 raise 成 `None`，`unwrap` 把它变成 panic。换成不溢出的生成器后，1,024 位、4,095 位的合法字符串都正常。标准库背了十分钟黑锅。

**工程处理**：输入上限 1,024 位。理由不只是绕开那个边界——十进制解析随位数超线性增长，4,000 位输入把循环从 126,000 exec/s 压到 400 exec/s。上限之后：50,000 次执行 397 ms、107 个签名、0 finding。

**教训**：fuzz 一个"非托管"的黑盒库时，**输入空间的定义和判据一样重要**。把 `0x1f` 喂给十进制解析器，测的是契约不是正确性；不设界就会得到一堆"标准库会 abort"的噪声，把真正的分歧埋掉。
---

### D23 · 11/22 · 维护模式：把"检查"变成一条命令

**背景**：功能和材料都超出申报承诺了，剩下 8 天最该做的事是**保证已有结论不被推翻**，而不是继续加功能。

**做了什么**

1. `script/healthcheck.sh` / `.ps1`：13 项检查，暖机后约 10 秒，失败即以非零码退出。
   - 三后端 `check --deny-warn` + 测试
   - 六个"应当 0 finding"的 target 用 `--fail-on-finding` 跑
   - 两个标准库 target（`@json` 50k、`@bigint` 20k）
2. `CHANGELOG.md`：0.1.0 → 0.5.2 每个版本改了什么、为什么。申报材料里"提交记录清晰"这件事，靠 `git log` 不够——评审不会逐条读 41 个提交。
3. CI 加 `healthcheck` job：每周一 03:00 UTC 自动跑 + `workflow_dispatch` 手动触发。上游 `@json` / `@bigint` 一变，这条会先红。
4. README 与使用指南各加一节"维护"。

**验证失败路径**（这比验证成功路径重要）

把其中一项换成 `varint --fail-on-finding`（它确实有 3 条 finding）跑了一遍：

```
FAIL  expected failure      0s
      findings : 3
      [mismatch] varint  input=ffffffff5c (5B)
at least one check failed
exit=1
```

失败会打印现场输出，退出码非零。**一个只会打印 PASS 的检查脚本等于没有检查。**

**为什么选维护模式**

`varint` 在 200 万次执行后仍是那 3 条同源 finding，`utf8` 两百万次零分歧——功能层面已经饱和。剩下的风险不在代码里，在**上游变化**和**文档腐烂**：标准库改了标签名（`base~` → `radix=`）、弃用了旧 API，这些都不是我们能控制的，只能靠一条能重跑的检查提前发现。
---

### D24 · 11/24 · `cmin`：把语料从 148 条压到 10 条

**做了什么**：`cmin` 子命令。按"本次执行命中的 id 集合"做贪心集合覆盖，保留仍能触达全部 id 的最小子集，同分时优先更短的输入。

```
corpus   : 148 inputs
coverage : 16 of 16 ids
kept     : 10 inputs (10 files written)
```

**三个实现上的坑**

1. **用错了集合**：第一版读 `@cov.seen_ids()`——那是**累积**集合，只有 `commit()` 会往里加。cmin 需要的是"这一条输入命中什么"，于是三条测试全红。加了 `@cov.current_ids()`（`reset` 会清的那份）才对。
2. **把哈希当数组下标**：无插桩 target 的形状签名是 Int32 哈希，可能有负数、也可能是 20 亿。第一版直接拿它当 `covered` 的下标 → 要么分配爆炸，要么负数被过滤掉。改成先把 id 压缩成 0..n-1 的紧凑序号。
3. **形状签名包含输入长度**：所以 `"a"` 和 `"bb"` 即使输出相同也算两个形状。这不是 bug，但测试得按这个语义写（否则会以为保留多了）。

**顺手修的 UX 问题**：`--corpus-dir` 在 wasm-gc 上什么都不写、也不报错——因为文件 IO 依赖 native 专属的 `proc`。现在会打印一行提示，并告诉用户该用哪条命令。

**为什么这个功能值得做**：语料库只增不减是设计（跑的时候忘记路径比目录大更糟），但它让"分享一份语料"变得不现实。cmin 把这一步变成一条命令，而且判据是覆盖而不是长度——压完可以再跑一轮确认没有丢路径。
---

### D25 · 11/24 · `cross`：把"多后端"从卖点变成可执行的检查

**做了什么**：两个子命令。

- `exec --target T --hex H`：跑一条输入，打印输出。
- `cross --target T [--max-execs N]`：同一批输入（种子 + 变异），本进程跑一遍，另一后端用 `moonrun <wasm> exec ...` 跑一遍，逐字节比较。

```
compared : 120 inputs against _build/wasm-gc/debug/build/cli/cli.wasm
mismatch : 0
```

`utf8`、`protobuf`、`varint` 各 120 条输入，全部 0 分歧。这才把申报书第一句话（"同一份代码在多个后端上应当一致"）变成了可执行的检查，而不是一句主张。

**灵敏度验证（比"0 分歧"更重要）**

第一次跑，`utf8` 报了 3 处分歧：

```
[mismatch] utf8  input= (0B)
      backends disagree: other=ok:1 local=ok:0
```

根因是**过期的 wasm 构建**：我刚给 `exec` 加了"`-` 表示空输入"的约定，但只重编了 native。旧构建把 `-` 当十六进制解析，于是两侧对空输入的处理不同。重编 wasm 后归零。

这条事故恰好证明机制有效：**它抓到了两个构建之间的真实行为差异**。否则"0 分歧"可能只是"两侧跑的是同一份代码"。

**工程细节**

- 空输入无法作为命令行参数传递（会被 shell 丢掉），用 `-` 约定，`exec` 里显式处理。
- 另一侧跑不出输出（构建缺失、崩溃）算 `skipped` 而不是 mismatch——坏掉的脚手架不是库的 bug。
- 每条约 100 ms，主要是进程启动；120 条约 15 秒，进 healthcheck 用 40 条。

**为什么值得做**：这是本项目和 libFuzzer / AFL 最本质的区别——C 生态里"同一份代码在两个后端行为不同"几乎不存在，而 MoonBit 有四个后端。一个只能发现"崩溃"和"结果错"的工具是通用工具；能发现"后端分歧"的工具才和这个生态绑定。
---

### D26 · 11/25 · 把覆盖率那条 issue 真的提给上游

草稿在 `docs/upstream-issues.md` 里放了两天，今天提了：[moonbitlang/moon#2647](https://github.com/moonbitlang/moon/issues/2647)。

**提之前做的三件事**

1. **找对仓库**：`--enable-coverage` 属于构建系统，所以是 `moonbitlang/moon`，不是 `moonbitlang/core`。
2. **查重**：搜了 `coverage` / `coverage binary`，只有 #413（自动加 coverage 依赖）比较接近但不是同一件事。
3. **用他们的模板**：上游有 Bug report / Feature Request 两个模板，这条是功能请求，按 Motivation / Detailed Description / Related Issues / Checklist 写。

**内容取舍**

- 给了三种可接受的解法（退出时 flush / 文档化的钩子或环境变量 / 构建期直接报错），而不是指定一种实现——维护者比我更清楚哪种成本低。
- 写了"`moon build --enable-coverage` 静默成功"这一点：这是最误导人的地方，看起来数据一定在某个地方。
- 没提 bigint 那条（复现不了，理由在 `docs/upstream-issues.md` 第 2 节）。

**为什么值得花这半小时**：验收讲"与 MoonBit 生态的相关性"。一个只在自己仓库里跑的工具，相关性是自证的；一条被上游看到的具体反馈，相关性是可验证的。而且这条反馈不是"你们有个 bug"，是"这里有块数据，接出来对下游有用"——对维护者来说成本低、收益明确。
---

### D27 · 12/19 · 验收未通过，原因：回归生成的测试编译不了

**反馈**：*回归生成器输出的测试含未定义调用和占位预期值，无法直接编译运行，不满足申报的可复用回归交付。*

**说的没错。** `--emit-test` 的输出一直是：

```moonbit
let output = varint(input)          // varint() 不存在
assert_eq(output, "<expected>")     // 占位值
```

我在 `docs/case-varint.md` 里甚至自己写过"生成的测试是**脚手架**，不是成品：它不知道你的函数签名，所以留了 TODO"——然后 README、验收、申报书里写的是"可直接粘进仓库的 `moon test` 块"。**这两句话不能同时成立。** 应该早点把文档里的措辞改成事实，或者把生成器做到配得上那句话。

**修法**：让生成器说一个它真的知道的判据——oracle。

1. 新增公开 API `@api.verdict(target, input) -> String`：对一条输入跑该 target 的 oracle 检查，返回 `""`（通过）或违规详情。
2. 重写模板：只用 `@core.parse_hex` 与 `@api.verdict`，断言"oracle 接受这条输入"，并在注释里给出需要声明的包导入。
3. 语义：**它现在会失败**（`the oracle still rejects this input`）——bug 还在，测试就该红；修好后变绿，从此保护这次修复。

**验证（这次是真的编译了）**：`script/verify-emit-test.sh` 把 `--emit-test` 的真实输出放进 `api/` 包当白盒测试（`@api.verdict` → `verdict`），跑 `moon test`：

```
PASS  emitted test compiled and ran; it fails on its assertion as designed
```

再补一条"已修 bug 的绿示例"：protobuf 的 tag 截断（0.4.0 已修）用同样的模板断言通过，证明模板是双向的。

**教训**：一个"模板"只要里面还有 TODO，就不能叫"可直接粘贴的测试"。把不确定的东西写成确定，或者把承诺降到事实——这次是前者。

**改动**：`api/api.mbt`（新增 verdict）、`report/report.mbt`（模板）、`script/verify-emit-test.sh`、`api/api_test.mbt`（3 条新测试 + 1 条已修示例）、文档若干；测试 145/126/126 → **148/129/129**，发布 0.8.0。
---

### D28 · 12/20 · 修完回归生成器之后，顺着找出来的三个真问题

`--emit-test` 修好（0.8.0）之后又按"它是不是对所有 finding 都对"去复查，发现三件事。

**1. 崩溃类 finding 生成的测试会把测试进程直接带走**

`--emit-test` 对 `boom` 的 crash finding 也生成了 `assert_eq(@api.verdict("boom", input), "")`。编译没问题，但 `verdict` 在进程内调用 `boom` target → abort → 整个 `moon test` 进程死掉，没有断言失败。改成：Crash finding 输出一段说明 + 隔离复现命令，不生成 `test` 块。`--seed-input de --isolate`（修好种子隔离之后）就是那条可复现的命令。

**2. 测试名可能重复**

名字原来是 `"regress: <target> #<len>"`。varint 的两条 finding 都是 5 字节 → 两个同名测试；MoonBit 会报 `duplicate_test` 警告。改成 `"regress: <target> @exec <exec>"`，exec 序号每个 finding 唯一。

**3. 种子输入从来没有做过 oracle 检查（而且隔离模式下它在父进程里跑）**

`Session::prime` 只记录覆盖率和语料，没调用 oracle。后果：
- `moonsting run --target varint --seed-input ffffffff34 --max-execs 50` → **0 findings**（这条输入明明是给定 bug 的）。
- `moonsting run --target boom --isolate --seed-input de` → 父进程直接 abort（exit 0xC0000409）。隔离的承诺"panic 不会杀死 run"对种子不成立。

修法：
- `prime` 改调 `consider_seed`，对每颗种子做与候选输入相同的 oracle 判定；
- 隔离模式下改调 `prime_isolated`：非空种子打包成一批交给 `execute_chunk`/`absorb`（空种子仍走进程内——hex 批格式带不了空行，而且内置种子里的空输入不会崩）。

副作用：varint 的种子 `ffffffff0f` 本来就触发 bug，所以 20k 的 findings 从 2 变 **3**，签名 16→18；utf8/arff/ini 等因种子处理变化签名也略有变化（124/37/26）。**这是预料中的**：种子以前被当成"保证安全"的输入，现在和其他输入一样会报 finding。

还顺手把 `moon` 生成的 `*.mbti` 加进 `.gitignore`、删掉工作区里未跟踪的 12 个生成文件。

**验证**：`--seed-input ffffffff34` 现在立刻报 finding；`--isolate --seed-input de` 跑完给出 `[crash] boom input=de`（exit 0，父进程活着）；`--emit-test` 对 boom 输出说明块；test 152/133/133 全绿，healthcheck 16 项全过。