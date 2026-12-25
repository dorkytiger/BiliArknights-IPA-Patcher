<div align="center">
  <img src="docs/assets/app-icon.png" alt="明日方舟 B 服补丁工具图标" width="108" height="108" />
  <h1>明日方舟 B 服补丁工具</h1>
  <p><strong>BiliArknights IPA Patcher · macOS / iOS</strong></p>
  <p>给《明日方舟》官服<strong>砸壳 IPA</strong> 打上 B 服（哔哩哔哩）登录补丁。<br />macOS 上拖入出包，iPhone / iPad 上也能本机打包，全程离线。</p>

  <p>
    <img src="https://img.shields.io/badge/macOS-14.0%2B-0284c7?style=flat-square" alt="macOS 14.0+" />
    <img src="https://img.shields.io/badge/iOS%20%2F%20iPadOS-16.0%2B-0284c7?style=flat-square" alt="iOS 16.0+" />
    <img src="https://img.shields.io/badge/Arknights-2.8.01%2B%20%E8%87%AA%E5%8A%A8%E9%80%82%E9%85%8D-0f766e?style=flat-square" alt="Arknights 2.8.01+ 自动适配" />
    <img src="https://img.shields.io/badge/License-MIT-475569?style=flat-square" alt="MIT License" />
  </p>
</div>

---

## 这是什么

本仓库基于 [MiohalationM/BiliArknights-IPA-Patcher](https://github.com/MiohalationM/BiliArknights-IPA-Patcher)（原版只有 iOS App），
额外增加了一个原生 **macOS 版**：在 Mac 上导入砸壳 IPA，十几秒生成 B 服 IPA，再用 SideStore 安装到 iPhone ——
不需要在手机上导出，也不用把 2.8 GB 的包搬来搬去。

两个客户端用的是同一份补丁引擎（`Packages/IPAPatcherCore`，macOS 版未改引擎），产物逐条目一致。

---

## macOS 版

<div align="center">
  <img src="docs/assets/screenshot-macos.png" alt="macOS 版主界面" width="420" />
  <br />
  <sub>拖入砸壳 IPA → 确认保存位置 → 十几秒出包 → Finder 定位成品</sub>
</div>

### 上手

1. 双击 `dist/ArknightsPatcher.app`（首次打开若被 Gatekeeper 拦截，右键 →「打开」）。
2. 把砸壳 IPA 拖进窗口，或 ⌘O 选包。
3. 「保存到」默认是源文件所在目录，可在开始前点「更改…」换目录。
4. 完成后点「在 Finder 中显示」，拿到 `Arknights-<版本>-b<构建>-bili-unsigned.ipa`，用 SideStore 安装到 iPhone。

其他入口：菜单里「文件 → 选择砸壳 IPA…」（⌘O）、「取消处理」（⌘.）、「在 Finder 中显示成品」（⇧⌘R）。
也可以把 IPA 拖到 App 图标上或用「打开方式」启动它，效果与界面里选包一致。

### 功能

- 拖放 / 文件面板选包；B 服图标与保留原图标二选一
- 六阶段进度与逐文件计数，可取消；取消或失败后引擎自动清理 `.partial`
- `PatchPhase` 状态机是唯一权威，非法迁移被拒绝（有单测穷举）
- 目标目录已有同名成品时先确认，不静默覆盖
- 关窗退出前若在打包，会先取消并等引擎清理完成
- 全程离线；ad-hoc 签名、未公证

### 构建

```bash
# 1. 恢复内置补丁底座（闭源载体不入库，从官方未签名包提取并按锁定哈希校验）
scripts/prepare-kit.sh ~/Downloads/ArknightsPatcher-1.2.1-build19-unsigned.ipa

# 2. 构建并打包到 dist/
scripts/build-mac-app.sh
open dist/ArknightsPatcher.app

# 可选：macOS 侧单测（状态机迁移 + 输入校验）
xcodebuild -project ArknightsPatcher.xcodeproj -scheme ArknightsPatcherMac \
  -destination 'platform=macOS' test
```

设计取舍、状态机、失败模型与验收记录见 [docs/MACOS_APP_PLAN.md](docs/MACOS_APP_PLAN.md)。

---

## iOS 版（原版）

<div align="center">
  <img src="docs/assets/screenshot-ingame.jpg" alt="游戏启动页右上角 B 服切服下拉菜单" width="680" />
  <br />
  <sub>游戏启动页实拍：右上角暗色悬浮切换按钮与下拉菜单，进入服务器后自动隐藏</sub>
</div>

<br />

| App 首页与打包设置 | 打包完成与导出（2.84 GB / 12.5 秒） |
| :---: | :---: |
| <img src="docs/assets/screenshot-home.jpg" alt="首页与打包设置" width="290" /> | <img src="docs/assets/screenshot-export.jpg" alt="打包完成与导出" width="290" /> |

1. 下载上游 [Releases](https://github.com/MiohalationM/BiliArknights-IPA-Patcher/releases/latest) 里最新的 `ArknightsPatcher-*-unsigned.ipa`。
2. 使用 **TrollStore（巨魔商店）** 或 **AltStore / SideStore / Sideloadly** 等工具安装到 iPhone / iPad。
3. 准备好已砸壳的《明日方舟》官服 IPA，在 App 首页点击 **「选择砸壳 IPA」**，十几秒后导出生成的 B 服 IPA 并同样安装到设备。
4. 打开游戏，在启动页点击右上角悬浮按钮切换到 **「B服」**，即可使用 B 站账号登录。

---

## 核心特性

- **macOS 原生 + iOS 本机打包**：同一份补丁引擎，两个客户端；全程离线，不上传文件，不改动原 IPA。
- **流式高速出包**：只重写发生变动的条目并做全包 CRC32 复核；2.84 GB 砸壳包在 iPhone 上约 12.5 秒、在 Mac 上约 20 秒。
- **融入游戏风格的切服交互**：右上角暗色按钮搭配自绘下拉菜单，支持启动页提前选服，弹出登录窗或进入主界面后自动收起。
- **通用本机自动适配**：所有官服砸壳 IPA 统一通过本机 IL2CPP 自动适配流程处理（已通过 `2.8.01 (Build 84)` 实测）；解析 IL2CPP v27–v35 元数据、表步长与全部 12 项 C# 成员字段偏移，经字节级 ABI 与段界校验后出包。
- **可选 B 服图标**：可替换为带「B」角标的桌面图标，也可保留原图标；修补后的客户端内已统一禁用应用内充值入口。

---

## 源码构建与验证

> 仓库不包含闭源第三方 SDK 载体 `payload.zip` 和构建好的 `.ipa`（均已 `.gitignore`）。
> 按上面 `scripts/prepare-kit.sh` 从官方未签名包恢复底座即可。

```bash
# 核心库测试（Zip64Kit + IPAPatcherCore；无需 payload.zip 也能全量通过）
swift test --package-path Packages/IPAPatcherCore

# 桥接层 C / Objective-C 单元测试
./Bridge/tests/run_tests.sh

# 生成 Xcode 工程（需安装 xcodegen）
xcodegen generate

# macOS 侧单测
xcodebuild -project ArknightsPatcher.xcodeproj -scheme ArknightsPatcherMac \
  -destination 'platform=macOS' test
```

桥接源码与底座打包流程详见 [Bridge/README.md](Bridge/README.md)，版本配置格式见 [docs/PROFILE_FORMAT.md](docs/PROFILE_FORMAT.md)。

---

## 参考项目

- B 服桥接与适配思路参考自：[lazhire/Arknights-Bilibili-for-IOS](https://github.com/lazhire/Arknights-Bilibili-for-IOS)

## 免责声明

- 本项目仅用于技术学习与研究（ZIP64 流式打包、Mach-O 注入与 IL2CPP 分析），不提供任何游戏本体或砸壳 IPA。
- 使用修改或重签名客户端可能违反游戏服务条款，相关账号风险与后果请自行承担。
- 本仓库自研源码以 [MIT License](LICENSE) 授权；第三方游戏本体、闭源 SDK 载体及美术资源的权利归各自权利人所有，本项目不提供也不授权任何第三方内容的再分发、售卖或付费代打包。
