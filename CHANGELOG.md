# 变更日志

按发布的版本倒序。每条都对应 `git log` 里的提交，写的是"为什么"，细节在 [DEVLOG.md](DEVLOG.md)。

## 0.9.0 — 2026-12-20

- **崩溃类 finding 不再生成一个会杀死测试进程的测试**：`--emit-test` 对 Crash finding 输出一段说明 + 隔离复现命令（`moonsting run --target boom --isolate --seed-input de`），不再生成 `test` 块——那样只会让 `moon test` 的进程直接 abort，没有可读的断言失败。
- **测试名带上 exec 序号**（`regress: varint @exec 304`）：同一 target、同一长度的两条 finding 不再生成重名测试（MoonBit 对重名测试给 deprecation 警告）。
- **种子也过 oracle**：`Session::prime` 以前只记录覆盖率、不做 oracle 检查，`--seed-input <坏输入>` 静默不报 finding。现在每颗种子都走与候选输入相同的判定（varint 的种子本身就触发 finding，20k 时 3 条）。
- **隔离模式下种子也交给 worker**：`--isolate --seed-input de` 以前会在父进程里跑种子并直接 abort（崩溃隔离失效，退出码 0xC0000409）。现在种子批也走 `execute_chunk`/`absorb`。
- `*.mbti` 加入 `.gitignore`。
- 测试 152 native / 133 wasm-gc / 133 js。
- **12-26 文档与 CI 修正**：验收文档还写着 v0.8.0 / 15 项自检，已更新为 v0.9.0 / 16 项；`continue-on-error` 对 "job was not acquired"（macOS arm64 runner 容量不足）不生效（12-25 实测该 run 变红），所以 macOS 的 test/native 腿只在每周 schedule / workflow_dispatch 跑，push 门禁只要求 ubuntu + windows。

## 0.8.0 — 2026-12-19

- **修 `--emit-test` 的输出不可编译**（验收反馈）：原来的模板里是 `varint(input)`（不存在的函数）和 `assert_eq(output, "<expected>")`（占位值）。现在是完整测试：只调用 `@core.parse_hex` 和新增的 `@api.verdict(target, input)`，断言 oracle 接受该输入（`""`），并注明需要的包导入。它编译通过、当前按设计失败（bug 还在），修好后变绿。
- 新增 `@api.verdict(target, input) -> String`：跑一次 oracle 检查，返回 `""` 或违规详情。
- 新增 `script/verify-emit-test.sh`：把 `--emit-test` 的真实输出放进一个包、`moon test` 一遍，确认它编译并按设计失败；healthcheck 增加这一项。

## 0.7.0 — 2026-11-24

- **`cross` 子命令**：跨后端差分。同一批输入（种子 + 变异）分别在本地进程和另一后端执行，逐字节比较输出；不一致即 `[mismatch]`。实测 `utf8`/`protobuf`/`varint` 各 120 条输入，0 处分歧。
- **`exec` 子命令**：跑一条输入并打印 target 输出，`cross` 用它驱动另一后端；`-` 表示空输入（空字符串参数会被 shell 丢掉）。
- healthcheck 增加 "build wasm-gc" 与 "cross-backend utf8" 两项，共 15 项。
- 灵敏度验证：首次运行报的 3 处分歧来自过期的 wasm 构建（改了 `exec` 但没重编），修好后归零——机制确实能抓到构建之间的行为差异。

## 0.6.0 — 2026-11-24

- **`cmin` 子命令**：语料最小化。按"覆盖的 id 集合"做贪心集合覆盖，保留仍能触达全部 id 的最小子集，同分优先短输入。实测 148 条 → 10 条，覆盖 16/16 不变。无插桩的 target 退回输出形状。
- **`--corpus-dir` 在非 native 后端会明确提示**：文件读写依赖 `proc`，此前在 wasm-gc 上静默什么都不写。
- 新增 `@cov.current_ids`：`seen_ids` 是累积集合，集合覆盖需要的是"本次执行"的 id，两者混用会导致 cmin 读到上一次的残留。
- `docs/upstream-issues.md`：给上游的 issue 草稿（覆盖率产物只由 `moon test` 产出），以及"bigint 那条为什么没提"的记录。

## 0.5.2 — 2026-11-22

- **去掉换基数往返检查**：标准库把 `parse_bigint` 的标签从 `base~` 改成 `radix=`，同一份源码无法同时编译过新旧两版。取舍是不钉死编译器版本，代价是少一条检查（十进制往返仍在）。

## 0.5.1 — 2026-11-22

- **`bigint` target 改用 `@string.parse_bigint`**：旧的 `BigInt::from_string` 已弃用，且对非法输入直接 abort；新 API 带 `raise`，`+5`、`0x1f` 这类输入从"杀掉进程"变成 `err:parse`。
- **更正一个错误结论**：此前记录"标准库在 ~1,024 位会 panic"。实际是测试脚手架的问题——LCG 在 Int32 上溢出，产生带负号的畸形字符串，`parse_bigint` 正确地 raise，`.unwrap()` 把它变成了 panic。生成器已修，结论已改。
- `findings.md` 重排：多次追加后出现了重复的 `## 5`、`## 6`，现在是连续的 1–11，两个标准库 target 合并为 §10。

## 0.5.0 — 2026-11-22

- **新增 `bigint` target**：标准库大整数解析的自洽性检查（parse → print → parse），输入上限 256 位。
- 记录两条关于标准库的观察，见 `docs/findings.md` §10.7。

## 0.4.0 — 2026-11-20

- **TLV 记录级变异**：解析 `[type][len][payload]` 记录，做复制/删除/长度 ±1/截断/类型归零/类型互换/追加终止符；二进制分派改成 protobuf → TLV → 长度 poke 的链式回退。
- **修 protobuf target 的 tag 截断**：六字节 tag 在范围检查之前被窄化成 Int32，截断后通过校验并重新序列化成不同字节（`9080a4da80253d`）。新变异器上线即抓到。
- `docs/演示脚本.md`：90 秒五幕演示稿。

## 0.3.0 — 2026-11-20

- **第一个标准库 target `stdjson`**：`@json.valid` 与 `@json.parse` 必须一致，`stringify` 的输出必须能再解析。故意不插桩，靠输出形状判新颖性。
- **完整 Apache-2.0 许可证**：此前是 15 行占位文件，版权人还是 `<your name>`。
- **`docs/使用指南.md`**：安装、五分钟上手、21 个参数、接入自己的 target、FAQ。
- **CI 自吃狗粮**：五个"应当 0 finding"的 target 用 `--fail-on-finding` 跑。

## 0.2.0 — 2026-11-19

- **protobuf 字段级变异**：复制/删除字段、非最小 varint、损坏 payload、翻转 wire type、改字段号。
- **插桩报告语义**：`@cov.declare_ids` 声明每个 target 真正用到的 id，报告从"空洞"变成"N of M declared branches never taken"。
- **三个新 target**：`fixed`（定宽表格）、`ini`（注释不变性）、`props`（properties 转义往返）。

## 0.1.0 — 2026-11-18

首个发布版本，包含：

- 引擎：变异（havoc / 结构化 / 字典 / splice / 边界）、语料库、四种 oracle、ddmin 最小化、finding 去重、text/jsonl/html 报告、回归测试生成。
- 执行：进程内、进程隔离（崩溃定位）、`--jobs` 并行、语料持久化（编号文件）。
- 反馈：手写插桩 + 输出形状回退、`--cov-report`。
- 12 个 target：`json` `csv` `varint` `decimal` `base64` `tlv` `utf8` `urlenc` `protobuf` `rle` `csvstrict` `arff`，外加崩溃演示 `boom`。
- 真实 finding：`varint` 的 32 位截断（3 条）、`decimal` 的溢出（1 条）。
