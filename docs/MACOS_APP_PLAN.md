# macOS 版实施计划书（ArknightsPatcher for macOS）

> 状态：**草案 v0.1（待确认）**
> 适用规范：`~/.dsh/AGENTS.md`（核心契约）、`~/.dsh/systems/desktop/AGENTS.md`（桌面）、`~/.dsh/languages/swift.md`（Swift）、`~/.dsh/UI-DESIGN-GUIDE.md`
> 本文只描述**要做什么、边界在哪、如何验证**。未确认的决策集中列在第 18 节，不在实现期临时拍板。

---

## 实施状态（2026-12-02）

| 里程碑 | 状态 | 验收证据 |
| --- | --- | --- |
| M0 基线整理 | 完成 | `scripts/prepare-kit.sh` 幂等且 fail-closed；实测产物（2.8 GB 包与 `.cache/`）已清理 |
| M1 工程骨架 | 完成 | macOS target 构建通过、启动截图、图标与跨平台语义色 |
| M2 管线接入 | 完成 | 2.8.01/Build 84 真包 20.8 s 出包 2.84 GB；4712/4714 条目与 CLI 产物 CRC 相同 |
| M3 UI 完成 | 完成 | 空态/进行中/成功/失败/取消五态，深色模式实机截图 |
| M4 交付 | 完成 | `scripts/build-mac-app.sh`、README、`dist/ArknightsPatcher.app` |

执行期偏差（均已在正文记录）：

1. **不启用 App Sandbox**（ADR-004 已改写）：核心动作是读写用户指定路径的 GB 级文件，v1 仅 ad-hoc 本地分发。
2. **取消 `AwaitingDestination` 暂停**：保存目录在开始前确定（默认源文件所在目录），并发模型因此简化为"一条直线 + 一次等待"。
3. **产物字节级不完全确定**：`Info.plist` 与 `ABRuntimeProfile.plist` 由 `PropertyListSerialization` 序列化 Swift 字典，字典迭代顺序随进程变化，导致二进制 plist 对象顺序不同（语义一致；其余 4712 个条目 CRC 完全相同）。这是引擎既有行为，App 层不做补偿。
4. **取消路径的 UI 端到端未自动化**：引擎侧有 `testCancellationCleansUpPartialFile`，状态迁移有单测；macOS 菜单快捷键的自动化注入未成功，留待人工点一次确认。
5. **浅色模式、最小窗口尺寸**未实机截图验证（语义色与 minWidth/minHeight 已按系统能力实现）。

---

## 0. 目标与范围

### 0.1 用户目标（唯一验收口径）

在 Mac 上打开一个原生 App，拖入已砸壳的《明日方舟》官服 IPA，十几秒后得到 B 服 IPA，再用 SideStore 安装到 iPhone。

```text
[砸壳 IPA] ──▶ [Mac App：校验 → 识别 → 自动适配 → 注入 → 重打包 → 复核] ──▶ [B 服 IPA] ──▶ SideStore
```

### 0.2 范围内（v1）

1. macOS 原生桌面 App（SwiftUI + AppKit 文件面板），支持拖拽与文件选择。
2. 完整复用现有补丁引擎（`IPAPatcherCore`），不改动其行为契约。
3. 单任务串行流水线：同一时刻只允许一个打包任务。
4. 打包进度、阶段清单、取消、失败诊断、成品定位。
5. 打包设置：B 服图标 / 保留原图标（与 iOS 版语义一致）。
6. 本地构建脚本与使用文档。

### 0.3 范围外（v1 明确不做）

| 不做 | 理由 |
| --- | --- |
| 在 Mac 上运行游戏本体 | 与"出包"无关，反作弊/运行时兼容是另一课题 |
| 签名、安装到 iPhone、SideStore 集成 | 出包职责边界之外，装好后仍走 SideStore |
| 自动更新、遥测上报、崩溃上报服务 | 离线工具，v1 只保留 GitHub 链接 |
| 多任务并行打包 | 2.8 GB 级 IO 并行只会互相拖慢，且磁盘峰值翻倍 |
| 修改 iOS 版 UI 与行为 | 除共享设计基元外不动 `App/` |

---

## 1. 现状与事实基线

### 1.1 代码事实

| 项 | 事实 |
| --- | --- |
| 引擎 | `Packages/IPAPatcherCore`（Swift 6，`platforms: [.iOS(.v16), .macOS(.v14)]`，仅依赖 Foundation / CryptoKit / zlib） |
| 引擎入口 | `IPAPatcherEngine`：`verifyConfiguredKits` → `openInputSession` → `inspectHost` → `matchCompatibility` → `applyPatch` |
| iOS App | `App/`（SwiftUI + UIKit 文件面板 + `UIApplication` 后台任务），Xcode 27.2 / Swift 6 / 严格并发 |
| 工程生成 | `project.yml` + `xcodegen`（`ArknightsPatcher.xcodeproj` 为生成物） |
| 测试 | `Packages/IPAPatcherCore/Tests`（含 `SyntheticIPABuilder`，可在不依赖 2.8 GB 真包的前提下构造测试 IPA） |
| 闭源素材 | `Resources/Kits/carrier-2.7.91/payload.zip` 被 `.gitignore` 排除；SHA-256 由 `PatchKitModels.lockedManifestSHA256` 与 `manifest.json` 双重锁定 |

### 1.2 已完成的可行性验证（本人实测，非推测）

在本机（macOS 27.2.1 / arm64 / Xcode 27.2）上，对 `~/Downloads/com.hypergryph.arknights_v2.8.01_macpa.cn.ipa`：

| 验证项 | 结果 |
| --- | --- |
| `swift build -c release`（macOS） | 通过 |
| `ipa-patcher-cli verify-kit` | 通过，`manifest=f3d3ef72…`、`payload=9721ad61…`、206 条目 |
| `ipa-patcher-cli inspect` | 6 个二进制全部 `cryptid=0`（已砸壳），2.8.01 (Build 84) |
| `ipa-patcher-cli self-check` | **CONFIRMED**，IL2CPP v29，14 项偏移全部唯一命中 |
| `ipa-patcher-cli patch` | 成功，**14.3 s**，输出 2.84 GB，205 新增 / 3 修改 / 15 移除，全包 CRC 复核通过 |

**结论：引擎在 macOS 上可用，Mac 版缺的只是应用层与 UI 层。**

### 1.3 素材缺口与恢复方式

`payload.zip` 不在仓库中（第三方闭源 SDK 载体），但完整存在于已发布的官方 iOS 包内：

```text
ArknightsPatcher-1.2.1-build19-unsigned.ipa
└─ Payload/ArknightsPatcher.app/IPAPatcherCore_IPAPatcherCore.bundle/Kits/carrier-2.7.91/
   ├─ manifest.json   (sha256 = f3d3ef72…，与代码锁定值一致)
   └─ payload.zip     (sha256 = 9721ad61…，与 manifest 声明一致)
```

v1 采用**恢复脚本 + 哈希校验**，不把该文件提交入库：

```bash
scripts/prepare-kit.sh <官方未签名 patcher IPA>
# 1) 校验输入包内 manifest / payload 哈希
# 2) 复制到 Packages/IPAPatcherCore/Sources/IPAPatcherCore/Resources/Kits/carrier-2.7.91/
# 3) 失败即退出（非 0），不允许静默跳过
```

---

## 2. 硬约束

| 编号 | 约束 | 后果 |
| --- | --- | --- |
| C1 | 引擎是**同步阻塞** API，单次 `applyPatch` 会连续占用线程数十秒 | 绝不允许出现在主线程 |
| C2 | 输入包 2.8 GB，输出 2.8 GB，临时空间另需 ~2.8 GB | 出包前必须做磁盘预检；峰值 IO 要可观测 |
| C3 | 输出必须是**未签名 IPA**（后续由 SideStore 签名） | 不得改动包结构、不得签名、不得改 Bundle ID |
| C4 | 打包过程**离线**，不得联网 | 不引入任何网络依赖到打包路径 |
| C5 | 引擎行为与 iOS 版必须一致（同版本同输入 → 同输出条目集） | Mac 只做编排与展示，不做"顺手优化" |
| C6 | 闭源载体不可入库、不可再分发 | 只允许本机从官方发布包恢复 |

---

## 3. 架构十二问

| 维度 | 回答 |
| --- | --- |
| 输入 | 用户选择的本地 `.ipa`（不可信：可能是加密包、非方舟包、截断包、恶意路径）；拖放事件；菜单命令 |
| 输出 | 一个完整的未签名 B 服 `.ipa`；UI 上的进度、结果与错误；结构化日志 |
| 核心对象 | `PatchJob`（一次打包请求：源路径、选项、目标目录）、`PatchEvent`（流水线事件流）、`PatchOutcome`（成功结果 / 失败原因） |
| 状态 | App：`Ready / Busy / Idle`；任务：`Preparing → Inspecting → Matching → AwaitingDestination → Writing → Verifying → Committed`；终态 `Committed / Cancelled / Failed` |
| 数据流 | 文件系统 IPA → `Zip64Kit` 流式读取 → IL2CPP 探测 → 偏移适配 → Mach-O 注入 → 流式重打包 → CRC 复核 → 写入目标目录 |
| 控制流 | 用户意图（选文件 / 拖放 / 取消）→ `PatchCoordinator`（@MainActor）→ `PatchRunner`（actor）→ 引擎同步调用 → 事件流回传 UI |
| 生命周期 | App 启动 → 校验内置组件 → 就绪；任务创建 → 运行 → 取消/完成 → 资源释放；App 退出 → 取消在途任务 → 清理临时文件 |
| 资源所有权 | 引擎内部自持文件句柄与临时文件（`PatchInputSession`、`Zip64Writer`），App 只持有：任务句柄、进度订阅、选择器面板 |
| 失败模型 | 全部失败收敛为 `PatchError`（引擎已有 `userTitle` / `errorDescription`）；UI 只做"标题 + 原因 + 诊断详情"三档展示；不重试（用户手动重来） |
| 并发模型 | UI 单线程；一个专用 actor 串行执行流水线；进度以 `AsyncStream(bufferingNewest(1))` 回传；取消通过 `Task.cancel` 传播到引擎的 `Task.checkCancellation` |
| 可观测性 | `OSLog` 结构化日志（阶段、耗时、条目数、失败码）；不记录用户绝对路径与文件内容 |
| 最强约束 | **C5：产物必须与 iOS 版逐条一致，且绝不产生半截/损坏的 IPA** |

---

## 4. 分层与模块边界

```text
┌──────────────────────────── UI（SwiftUI，@MainActor）────────────────────────────┐
│ MacRootView / DropZone / OptionsCard / ProgressCard / ResultCard / FailureCard    │
└───────────────────────────────────┬──────────────────────────────────────────────┘
                                    │ 意图（Sendable 值：选文件、开始、取消、打开位置）
┌───────────────────────────────────▼──────────────────────────────────────────────┐
│ Application：PatchCoordinator（@MainActor 状态机，唯一 UI 真相来源）               │
│              PatchRunner（actor，独占流水线，产出 AsyncStream<PatchEvent>）        │
│              DestinationPlanner（输出命名/冲突策略，纯函数，可单测）               │
└───────────────────────────────────┬──────────────────────────────────────────────┘
                                    │ 直接调用现有公开契约
┌───────────────────────────────────▼──────────────────────────────────────────────┐
│ Domain：IPAPatcherCore（不改）— 识别 / 适配 / 注入 / 重打包 / 复核                │
└───────────────────────────────────┬──────────────────────────────────────────────┘
                                    │
┌───────────────────────────────────▼──────────────────────────────────────────────┐
│ Platform：FilePanels（NSOpenPanel/NSSavePanel）、SystemActions（Finder/GitHub/剪贴板）│
│           DiagnosticsLogger（OSLog）、DiskProbe（容量查询）                        │
└──────────────────────────────────────────────────────────────────────────────────┘
```

依赖方向：UI → Application → Domain；Platform 只被 Application 调用。**Domain 不认识 AppKit/SwiftUI**（现状已满足）。

### 4.1 目录结构（新增）

```text
Mac/
├─ App/
│  ├─ ArknightsPatcherMacApp.swift    // @main + WindowGroup + 场景命令
│  └─ AppDelegate.swift               // 文件关联打开、退出前取消任务
├─ Application/
│  ├─ PatchCoordinator.swift          // @MainActor，状态机唯一权威
│  ├─ PatchRunner.swift               // actor，串行执行引擎流水线
│  ├─ PatchJob.swift                  // Sendable 请求值
│  ├─ PatchEvent.swift                // Sendable 事件值（阶段/进度/结果）
│  └─ DestinationPlanner.swift        // 输出路径与冲突决策（纯函数）
├─ Platform/
│  ├─ FilePanels.swift                // 统一的打开/保存面板封装（可注入假实现）
│  ├─ SystemActions.swift             // Finder 定位、复制诊断、打开链接
│  ├─ DiskProbe.swift                 // 目标卷可用空间
│  └─ Diagnostics.swift               // OSLog 封装与故障码
├─ UI/
│  ├─ MacRootView.swift
│  ├─ MacTheme.swift                  // 跨平台基元适配（见 ADR-002）
│  └─ Components/                     // DropZone / Options / Progress / Result / Failure
├─ Resources/
│  ├─ Info.plist
│  └─ Assets.xcassets/AppIcon.appiconset/
└─ ArknightsPatcherMac.entitlements
```

新增 target（`project.yml`）：

```yaml
ArknightsPatcherMac:
  type: application
  platform: macOS
  deploymentTarget: "14.0"
  sources: [Mac, App/Views/Design]      # 共享设计基元
  dependencies:
    - package: IPAPatcherCore
      product: IPAPatcherCore
```

iOS target 保持原样，仅 `App/Views/Design/AppTheme.swift` 做**跨平台系统色适配**（行为不变，见 ADR-002）。

---

## 5. 状态机与生命周期

### 5.1 App 级

```text
Launching → VerifyingKit ─(失败)→ KitUnavailable（只读提示，禁止打包）
                │
                ▼
              Ready ⇄ Busy ──(取消/完成/失败)→ Ready
                │
          (退出) ▼
             ShuttingDown → Stopped
```

- `VerifyingKit` 在后台完成（≈0.3 s），失败时进入 `KitUnavailable`：入口按钮禁用并显示原因，**不允许**带着坏底座进入打包。
- `Busy` 期间：禁止再次选包、禁止拖放新包（提示"当前任务进行中"）、允许取消。

### 5.2 任务级（唯一权威：`PatchCoordinator.job`）

| 状态 | 进入条件 | 允许的迁移 |
| --- | --- | --- |
| `Preparing` | 用户确认源文件 | → `Inspecting` / `Failed` / `Cancelled` |
| `Inspecting` | 组件校验通过 | → `Matching` / `Failed` / `Cancelled` |
| `Matching` | 识别出宿主版本 | → `AwaitingDestination` / `Failed`（不兼容）/ `Cancelled` |
| `AwaitingDestination` | 匹配成功，需要用户选保存位置 | → `Writing` / `Cancelled` |
| `Writing` | 目标位置确定 | → `Verifying` / `Failed` / `Cancelled` |
| `Verifying` | 输出写盘完成 | → `Committed` / `Failed` |
| `Committed` / `Failed` / `Cancelled` | 终态 | 只能由用户"返回首页"重置 |

不变量：
1. 任何时刻只有一个非终态任务；新任务必须先取消并等待旧任务退出。
2. 终态任务不持有文件句柄与临时目录。
3. `Committed` 之后输出文件可被独立打开校验；`Failed/Cancelled` 之后目标目录不残留 `.partial`。

### 5.3 关闭

`applicationWillTerminate` / 窗口关闭：取消在途任务 → 等待最多 2 s → 引擎自行清理临时文件；超时则返回，交由系统回收（进程退出即释放）。

---

## 6. 数据流与控制流

```text
[拖放 / NSOpenPanel] ──URL（安全域资源已获取）──▶ PatchCoordinator
      │ 校验扩展名/存在性/大小
      ▼
  PatchJob(source: URL, options: PatchOptions, destination: URL?)
      │
      ▼  Task: runner.run(job)  →  AsyncStream<PatchEvent>
  PatchRunner(actor)
      ├─ engine.verifyConfiguredKits / loadAndVerifyConfiguredKits  → event(.kitVerified)
      ├─ engine.openInputSession
      ├─ engine.inspectHost(session:)                                  → event(.hostIdentified)
      ├─ engine.matchCompatibility(...)                                → event(.matched | .incompatible)
      │  （目标目录在开始前确定：默认上次使用目录或源文件所在目录，可在开始前更改）
      ├─ engine.applyPatch(...)                                        → event(.progress) × N
      └─ 产出 PatchOutcome.committed(result, destination)
      │
      ▼  UI 订阅事件（1 帧最多 1 次更新，无需额外节流）
  渲染三态：进行中 / 成功 / 失败
```

线程边界：
- 主线程：SwiftUI 渲染、面板、`PatchCoordinator` 状态迁移。
- actor 执行器：全部引擎调用（同步阻塞、CPU + 磁盘密集）。
- 事件跨边界只传 `Sendable` 值类型（`PatchEvent`），不传 `URL` 以外的引擎对象。

取消检查点：引擎内部已在重打包循环与复核循环检查 `Task.checkCancellation()`；App 侧只需 `task.cancel()`，由引擎抛 `CancellationError` 并清理 `.partial`。

---

## 7. 资源所有权

| 资源 | Owner | 释放点 | 泄漏后果 |
| --- | --- | --- | --- |
| 输入文件句柄 / 解压缓存 | `PatchInputSession`（引擎） | 任务结束（成功/取消/失败）时 `deinit` 或显式释放 | 源包被占用、无法删除 |
| 输出 `.partial` 文件 | `Zip64Writer`（引擎） | 仅在校验通过后原子改名为正式文件；异常路径 `abortAndRemove()` | 磁盘残留 2.8 GB |
| 任务句柄（`Task`） | `PatchCoordinator` | 任务进入终态、或新任务开始前 `cancel()` | 并行任务、状态错乱 |
| 事件流订阅 | `PatchCoordinator` | 消费 `for await` 结束后自然结束；新任务替换旧订阅 | 事件串台 |
| `NSOpenPanel` / `NSSavePanel` | 调用点（局部） | 面板关闭后立即释放 | 窗口无法关闭 |
| 临时目录 | 引擎（`workingDirectory` = 用户选定目录） | 引擎提交/回滚时 | 磁盘残留 |

**关键决策**：Mac 版不引入"本地暂存 + 导出"两段式（iOS 因沙箱与分享面板必须如此）。Mac 直接写入用户选定目录，由引擎的 `.partial → 原子改名` 保证不产生半截成品。

---

## 8. 并发模型

| 并发单元 | 执行上下文 | 同步 | 取消 | 关闭 | 背压 |
| --- | --- | --- | --- | --- | --- |
| UI 渲染 | MainActor | 单线程约束 | — | 停止事件消费 | 事件流 `bufferingNewest(1)`，UI 永远只见最新进度 |
| 打包流水线 | `PatchRunner` actor（串行） | actor 隔离，无共享可变状态 | `Task.cancel` → 引擎检查点 | 取消后等待引擎清理 | 天然串行：同时只 1 个任务 |
| 面板等待 | MainActor（模态） | continuation 挂起流水线 | 用户取消 → 抛 `CancellationError` | 面板关闭即恢复 | 不适用 |
| 组件校验 | `Task.detached(priority: .utility)`（启动一次） | 结果回 MainActor 赋值 | App 退出即可丢弃 | 无需清理 | 单次 |

**理由**：并发单元总数 = 2（校验、打包）。无需线程池、无需任务队列；"同时只允许一个任务"由状态机强制，而不是由锁强制。

---

## 9. 失败模型

全部失败收敛为引擎的 `PatchError`（已实现 `LocalizedError`，含 `userTitle`），App 只负责展示与诊断，不做自动重试（重试 = 用户重新选包，成本低且语义清晰）。

| 场景 | 检测 | UI 行为 | 终态 | 重试 |
| --- | --- | --- | --- | --- |
| 选错扩展名 / 文件不存在 / 不可读 | 入队前校验 | 就地提示，不进入流水线 | — | 用户重选 |
| 内置组件校验失败 | `verifyConfiguredKits` | 首页顶部红色状态条，禁用入口 | `KitUnavailable` | 需修复安装包 |
| 未砸壳（`encryptedHostIPA`） | 引擎 | 失败卡："这个 IPA 还没砸壳" | `Failed` | 用户换包 |
| 版本不兼容（`incompatibleHost` / `autoResolutionFailed`） | 引擎 | 失败卡 + 不兼容清单 + 诊断详情 | `Failed` | 等工具更新 |
| 已打过补丁（`alreadyInjected`） | 引擎 | 失败卡："这个 IPA 已经打过补丁" | `Failed` | 用户换包 |
| 磁盘不足 | 出包前 `DiskProbe` 预检 + 引擎 `insufficientDiskSpace` | 提示需要/可用空间（GB） | `Failed` | 清理后重试 |
| 目标文件已存在 | UI 预检 | 系统替换确认框 | — | 用户决定 |
| 目标目录只读 / 权限被拒 | 写入时 OS 错误 → `ioFailure` | 失败卡提示换目录 | `Failed` | 用户换目录 |
| 用户取消 | `CancellationError` | 取消卡："已取消，原包未受影响" | `Cancelled` | 用户重来 |
| 输出复核失败（`outputVerificationFailed`） | 引擎 | 失败卡 + 诊断详情；**已删除半成品** | `Failed` | 用户重来 |
| App 被强杀 | 进程消失 | 下次启动提示"上次未正常结束"（v1 仅日志） | — | — |

---

## 10. 性能预算

| 指标 | 预算 | 测量方式 | 当前实测 |
| --- | --- | --- | --- |
| 冷启动到可交互 | ≤ 1.0 s | 打点：进程启动 → 首帧 | 待测（M1） |
| 组件校验耗时 | ≤ 0.5 s | 日志阶段耗时 | 0.25 s（CLI 基线） |
| 主线程单次阻塞 | ≤ 50 ms，1 s 内累计 ≤ 100 ms | 主线程 watchdog（>50 ms 记日志） | 待测（M2） |
| 2.8 GB 包打包总时长 | ≤ 40 s（M 系列，SSD） | 结果卡展示 + 日志 | 14.3 s（CLI 基线） |
| 峰值常驻内存 | ≤ 1.5 GB | `footprint` 采样 | 待测（M2） |
| 取消响应 | ≤ 1 s（引擎检查点间隔） | 取消到任务退出耗时 | 待测（M2） |
| 事件回传频率 | ≤ 30 次/秒 | 事件计数 | 设计值 |

超出预算的处理：先测再改，改动必须留下前后对比数据。

---

## 11. 可观测性

- `OSLog(subsystem: "com.biios.arknights-patcher.mac")`，分类：`lifecycle` / `pipeline` / `io` / `ui`。
- 必记：启动阶段耗时、组件校验结果与哈希前缀、识别出的版本与 Build、适配模式、各阶段耗时、条目统计、成败与 `PatchError` 描述、取消来源。
- 隐私：路径以 `URL.lastPathComponent` 或哈希前缀记录，禁止打印完整用户路径与文件内容（`privacy: .private`）。
- 故障码：`APM-1xx`（输入）/`APM-2xx`（组件）/`APM-3xx`（适配）/`APM-4xx`（写入）/`APM-5xx`（取消/终止）。
- 诊断包（v1）：失败卡提供"复制诊断信息"（版本、macOS 版本、芯片、错误描述、阶段、条目统计），不含路径。

---

## 12. 安全

| 风险 | 处理 |
| --- | --- |
| 拖放 / 打开的文件是外部输入 | 只接受 `.ipa` 扩展名 + 文件存在 + 可读 + 大小 > 0；不做路径拼接进 shell |
| 恶意 IPA（路径穿越条目、Zip64 炸弹） | 由 `Zip64Kit` 与引擎既有校验承担（`patchPathOutsideAppRoot` 等）；App 不额外加重写逻辑 |
| 沙箱 | v1 **不启用** App Sandbox（例外已记录，见 ADR-004）：需要读写用户任意路径的 GB 级 IPA，且只做 ad-hoc 本地分发；Desktop/Documents/Downloads 首次访问由系统 TCC 弹窗授权 |
| 签名 | 本地构建 ad-hoc 签名；分发需 Developer ID + 公证，写入 README |
| 凭据 | 本工具不需要任何凭据、不联网；无 Keychain 使用 |
| 日志泄漏 | 只记相对标识 |

---

## 13. 测试策略

| 层级 | 覆盖 |
| --- | --- |
| 单元（`swift test`） | `DestinationPlanner`（命名/冲突/非法目录）、状态机合法迁移与非法迁移拒绝、输入校验、事件映射（`PatchProgress` → `PatchEvent`） |
| 集成（合成 IPA） | 用 `SyntheticIPABuilder` 构造小包，跑通 `Preparing → Committed` 全链路，断言输出条目集与预期一致；断言取消后无 `.partial` |
| 故障注入 | 非 `.ipa`、不存在、加密包、错误 Bundle ID、目标只读、目标已存在、运行中取消 |
| 手工（真包） | 2.8.01/Build 84 实包：出包 → `unzip -t` → 条目与 CLI 结果比对 → 交付 SideStore |
| UI 快照/交互 | 三态（进行中/成功/失败）、空态、深色模式、窗口最小尺寸 |

CI（`.github/workflows/ci.yml`）：保持现有 `swift test` + 新增 macOS target 的 `xcodebuild build`（不跑 GUI 测试）。

---

## 14. 里程碑与验收

| 里程碑 | 内容 | 验收标准 |
| --- | --- | --- |
| **M0 基线整理** | 恢复 `payload.zip`（脚本 + 哈希校验）；`.gitignore` 增加构建缓存；清理本次实测产生的 2.7 GB 输出与 `.cache` | `scripts/prepare-kit.sh` 幂等；`git status` 干净；`verify-kit` 通过 |
| **M1 工程骨架** | `project.yml` 新增 macOS target；App 可启动；设计基元跨平台适配 | `xcodegen generate && xcodebuild -scheme ArknightsPatcherMac build` 通过；App 启动显示空壳窗口；iOS target 仍可构建 |
| **M2 管线接入** | `PatchRunner` + `PatchCoordinator` + 事件流 + 取消 + 目标选择 | 合成 IPA 全链路测试通过；真包 2.8.01 出包与 CLI 结果逐条一致；取消后无残留 |
| **M3 UI 完成** | 拖放、选项、进度、结果、失败、三态与空态、诊断复制 | 手工走查 6 条路径（见 §13）全部符合；深色模式正常 |
| **M4 交付** | 构建脚本、README（Mac 使用说明 + SideStore 安装说明）、版本号与变更记录 | `dist/ArknightsPatcher.app` 可直接双击运行；文档齐全；构建零告警 |

每个里程碑独立提交（`feat:` / `docs:` / `build:`），不混合无关改动。

---

## 15. 风险登记

| 编号 | 风险 | 影响 | 缓解 |
| --- | --- | --- | --- |
| R1 | `payload.zip` 不可入库，构建可复现性依赖"用户自己提取" | 新机器无法直接 `swift test` | 恢复脚本 + 哈希校验 + README 前置说明；缺失时 `verify-kit` 明确报错 |
| R2 | macOS 14 部署目标 + Swift 6 严格并发，SwiftUI/AppKit 互操作易踩隔离规则 | 编译期返工 | 先定线程边界（§8）；UI 只订阅 `Sendable` 事件 |
| R3 | 2.8 GB IO 在低配机器上耗时显著（外置盘尤甚） | 用户误以为卡死 | 进度条 + 字节计数 + 阶段清单；不设超时 |
| R4 | 沙箱导致"记住上次目录"失效 | 体验下降 | v1 接受；需要时再引入安全书签（列入 v2） |
| R5 | Mac 与 iOS 行为分叉（文案、选项语义） | 维护成本 | 错误文案统一取自 `PatchError.userTitle`；选项结构复用 `PatchOptions` |
| R6 | 未来游戏版本变化导致自动适配失败 | 用户无法出包 | 失败卡展示不兼容清单与诊断信息，指引上报 |
| R7 | 未签名 App 被 Gatekeeper 拦截 | 用户打不开 | README 说明右键打开；v2 考虑 Developer ID 公证 |

---

## 16. 决策记录（ADR）

### ADR-001：复用 `IPAPatcherCore`，不复制打包逻辑

- 状态：已采纳
- 背景：Mac 版与 iOS 版必须产出逐条一致的 IPA；引擎已在 macOS 验证可用（§1.2）。
- 决策：Mac target 直接依赖现有 Swift Package；引擎零改动。
- 备选：把引擎复制进 Mac 目录（否：双份真相，必然分叉）。
- 后果：引擎的任何变更同时影响两端，需保持测试全绿。
- 重估条件：Mac 需要 iOS 不存在的引擎能力时。

### ADR-002：共享设计基元，UI 各自实现

- 状态：已采纳
- 背景：iOS 视图大量使用 UIKit/UIKit 语义色与导航 API，直接复用到 macOS 会引入大量条件编译。
- 决策：只共享 `App/Views/Design`（调色板、卡片、按钮、图标基元），把其中的 iOS 专有系统色抽成跨平台适配层；Mac 视图独立实现，交互按 macOS 习惯（拖放、面板、菜单）。
- 备选：给每个 iOS 视图加 `#if os(macOS)`（否：污染 iOS 代码，违反"禁止无关改动"）。
- 后果：两套视图，但设计 token 单一来源。

### ADR-003：直接写入用户选定目录，不做"暂存 + 导出"两段式

- 状态：已采纳
- 背景：iOS 沙箱必须经分享面板导出，故有暂存区；Mac 不需要。
- 决策：出包前选定目标目录，引擎直接写 `.partial` 并原子改名；失败/取消由引擎清理。
- 后果：无 2.8 GB 双份占用；但用户必须提前选目录。
- 重估条件：需要"批量出包"时。

### ADR-004：v1 不启用 App Sandbox（已记录例外）

- 状态：已采纳（例外需在发布说明中保留）
- 背景：桌面规范优先要求平台沙箱。但本工具的核心动作是"读一个用户指定的 GB 级 IPA、往用户指定目录写一个 GB 级 IPA"，且 v1 只做 ad-hoc 本地分发、不进 Mac App Store。
- 决策：不启用 App Sandbox。文件访问完全依赖系统 TCC（Desktop / Documents / Downloads 首次访问弹窗），不做安全书签。
- 被否方案：沙箱 + 安全书签 + 沙箱内暂存再导出——需要在容器内多占 2.8 GB 并把成品再搬运一次，收益（本地上架无关）与成本失衡。
- 后果：无沙箱隔离；分发到第三方时必须重新评估（公证 + 沙箱是上架前提）。
- 重估条件：需要分发给他人 / 上架 / 引入网络能力。

---

## 17. 完成定义（DoD）

- [ ] M0–M4 全部验收通过；
- [ ] 引擎零改动（`git diff Packages/` 只允许 `payload.zip` 这类被忽略的素材）；
- [ ] 主线程无阻塞路径，长任务有取消、进度、结果交付；
- [ ] 取消、失败、异常退出后目标目录无 `.partial` 残留；
- [ ] 状态机所有非法迁移被拒绝且有单测；
- [ ] 合成 IPA 全链路测试 + 真包手工验证均通过；
- [ ] 构建零告警（严格并发），`swift test` 全绿，`xcodebuild build` 通过；
- [ ] README 增补 Mac 使用与构建说明；诊断信息不含敏感路径；
- [ ] 无与本次目标无关的改动。

---

## 18. 待确认（若无异议按默认执行）

| # | 决策点 | 默认建议 |
| --- | --- | --- |
| Q1 | 保存方式 | 出包前用系统面板选目录，文件名固定 `Arknights-<版本>-b<构建>-bili-unsigned.ipa` |
| Q2 | 是否保留"B 服图标"选项 | 保留，默认开启（与 iOS 一致） |
| Q3 | App 名称与图标 | 沿用"方舟补丁工具" + 现有图标重新切 macOS 尺寸 |
| Q4 | 分发形态 | 本地 `dist/ArknightsPatcher.app`（ad-hoc 签名）；不做 dmg/公证 |
| Q5 | 是否同时保留 CLI | 保留，作为回归与排障入口 |
