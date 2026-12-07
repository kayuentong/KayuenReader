# KayuenReader

原生 macOS PDF 阅读器 MVP（SwiftUI + PDFKit），灵感来自 MarginNote：本地资料库、页内高亮笔记、脑图节点跳转原文。

> **说明：** 本仓库在云端 Linux 环境中脚手架完成，**无法在此环境编译或打包 `.dmg`**。请在 Mac 上用 Xcode 打开并运行。

## 环境要求

- macOS 14.0+
- Xcode 15+（建议 16+）
- Apple Silicon 或 Intel Mac

## 如何打开并运行

1. 克隆仓库：
   ```bash
   git clone https://github.com/kayuentong/KayuenReader.git
   cd KayuenReader
   ```
2. 双击打开 `KayuenReader.xcodeproj`，或在终端执行：
   ```bash
   open KayuenReader.xcodeproj
   ```
3. 在 Xcode 顶部选择 scheme **KayuenReader** 与自己的 Mac 作为运行目标。
4. 若提示签名：在 Target → Signing & Capabilities 中勾选你的 Team（个人免费账号即可用于本机运行）。
5. 按 `⌘R` 运行。

### 命令行构建（可选）

```bash
xcodebuild -scheme KayuenReader -configuration Debug -destination 'platform=macOS' build
```

## v1 功能

1. **资料库文件夹**：选择一个本地文件夹；递归扫描 PDF；路径与安全作用域书签会持久化；启动或手动可重新扫描。PDF **不会复制**进 App，按原路径引用。
2. **阅读与标注**：打开 PDF；拖选文字后点「从选区创建标注」（或 `⌘⇧H`）；保存页码 + 矩形锚定的高亮与笔记。
3. **脑图**：新标注会自动生成节点；可拖动、可手动加主题节点；点击关联节点会跳到对应 PDF 位置。
4. **本地持久化**：SQLite 数据库位于 Application Support（`~/Library/Application Support/KayuenReader/kayuenreader.sqlite`）。

## 关于 DMG

当前云端 Agent 运行在 **Linux** 上，没有 Xcode / `hdiutil`，**不能产出可安装的 macOS DMG**。若需要分发安装包，请在本机 Mac 上 Archive，或后续再加公证与打包脚本。

## 目录结构

```
KayuenReader.xcodeproj/   # Xcode 工程
KayuenReader/
  KayuenReaderApp.swift
  Models/
  Persistence/            # SQLite
  Services/               # 书签、扫描
  ViewModels/
  Views/                  # 资料库 / PDF / 脑图
```

## 许可

MIT（见 `LICENSE`）。
