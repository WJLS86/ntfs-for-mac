<p align="center">
  <img src="Assets/MacNTFSIconBase.png" width="128" height="128" alt="NTFS for Mac icon">
</p>

<h1 align="center">NTFS for Mac</h1>

<p align="center">
  面向 Apple Silicon Mac 的原生 NTFS 图形化管理工具
</p>

> [!IMPORTANT]
> 本项目是 NTFS 卷管理界面，不是独立的 NTFS 文件系统驱动。只读挂载可使用 macOS 系统能力；读写挂载必须依赖已安装的商业 NTFS 驱动，或 `macFUSE + ntfs-3g`。

## 项目简介

NTFS for Mac 是一个使用 SwiftUI 编写的 macOS 应用，参考 Paragon NTFS 的使用方式，将 NTFS 磁盘检测、挂载、卸载和安全推出集中到图形界面中。

项目面向个人使用场景，仅构建 Apple Silicon（arm64）版本。应用通过 Disk Arbitration 监听磁盘事件，不依赖固定间隔轮询；插入或移除 NTFS 磁盘后，卷列表会自动更新。

## 主要功能

- 自动检测 NTFS 移动硬盘和 U 盘的接入、移除及状态变化。
- 图形化执行只读挂载、读写挂载、卸载和安全推出。
- 自动识别 Paragon NTFS、Omni NTFS、Tuxera NTFS、macFUSE 与 `ntfs-3g`。
- 按优先级选择读写后端：商业驱动、macFUSE FSKit、macFUSE 传统后端。
- 提供“测试开源后端”模式，无需卸载商业驱动即可检查 macFUSE/ntfs-3g。
- 支持从 App 中选择本地 macFUSE `.pkg` 或 `.dmg` 安装文件。
- 菜单栏常驻，可快速查看卷状态并执行常用操作。
- 管理员授权通过 macOS 系统窗口完成，不要求用户复制终端命令。
- 挂载点自动避让重名目录，并带有命令超时保护。

## 后端选择

| 优先级 | 后端 | 条件 | 说明 |
| --- | --- | --- | --- |
| 1 | Paragon / Omni / Tuxera | 已安装并获得系统授权 | 优先使用商业或系统级 NTFS 驱动 |
| 2 | macFUSE FSKit + ntfs-3g | macOS 15.4+、macFUSE 5+、ntfs-3g | 显式使用 `backend=fskit` |
| 3 | macFUSE + ntfs-3g | macFUSE 与 ntfs-3g 均可用 | 传统兼容后端 |

没有任何读写后端时，应用仍可使用 macOS 自带能力尝试只读挂载 NTFS 卷。

## 系统要求

- Apple Silicon Mac（arm64）。
- App 最低部署目标：macOS 13。
- 主要兼容目标：macOS 26 和 macOS 27。
- Xcode Command Line Tools，包含 Swift 6 编译器。

macOS 27 的实际 NTFS 读写兼容性取决于所安装驱动是否明确支持该系统版本。升级 macOS 前，请先确认 Paragon、Omni、Tuxera 或 macFUSE 的兼容说明。

## 安装读写组件

### 商业驱动

安装并启用 Paragon NTFS、Omni NTFS 或 Tuxera NTFS 后，应用会优先检测并使用对应驱动。

### 开源后端

开源读写方案需要同时安装：

1. [macFUSE](https://macfuse.github.io/)
2. [ntfs-3g](https://ports.macports.org/port/ntfs-3g/)

使用 MacPorts 安装 ntfs-3g：

```bash
sudo port install ntfs-3g
```

macFUSE 属于系统组件，安装后可能需要在“系统设置”中允许相关扩展并重启。项目不会静默安装驱动，也不会绕过 macOS 的安全授权。

## 构建

构建 Release 版本：

```bash
./scripts/build.sh
```

构建 Debug 版本：

```bash
CONFIGURATION=debug ./scripts/build.sh
```

构建产物位于：

```text
outputs/Mac NTFS.app
```

构建脚本固定生成 arm64 可执行文件，使用 Swift 6 完整并发检查，并进行本地 ad-hoc 签名与签名验证。

## 测试

```bash
./scripts/test.sh
```

测试不会调用 `diskutil` 或执行真实磁盘挂载，当前覆盖：

- NTFS 后端优先级。
- 挂载点名称清理与冲突处理。
- FSKit 挂载参数生成。
- Shell 标准输出读取和超时处理。

## 项目结构

```text
Sources/MacNTFSAssistant/
├── AppModel.swift                # 应用状态与业务流程
├── ServiceProtocols.swift        # 可测试的服务接口
├── DependencyInspector.swift     # 驱动和工具探测
├── DiskMonitor.swift             # Disk Arbitration 事件监听
├── DiskService.swift             # NTFS 卷扫描
├── MountService.swift            # 挂载、卸载与推出
├── NTFS3GCommandBuilder.swift    # ntfs-3g 挂载脚本生成
├── Shell.swift                   # 命令执行、输出与超时
├── ContentView.swift             # 主界面容器
├── SidebarView.swift             # 卷列表与依赖状态
├── VolumeDetailView.swift        # 卷详情和操作区
├── DetailPanels.swift            # 状态、安装和日志面板
└── DesignSystem.swift            # 颜色与通用控件样式
```

## 安全提示

NTFS 写入属于高风险文件系统操作。使用读写挂载前请备份重要数据，并避免：

- 写入过程中断电或强制关机。
- 未卸载磁盘就直接拔出设备。
- 同时使用多个 NTFS 驱动接管同一个卷。
- 在文件系统异常时继续写入数据。

本项目无法保证第三方驱动、macFUSE、ntfs-3g 或未来 macOS 版本不会出现兼容问题。请先使用非重要磁盘进行测试。

## 已知限制

- 仅支持 Apple Silicon，不提供 Intel 构建。
- 当前构建使用 ad-hoc 签名，尚未进行 Developer ID 签名和 Apple 公证。
- App 本身不包含 macFUSE 或 ntfs-3g 安装包。
- 读写性能和稳定性取决于所选 NTFS 后端。

## 许可证

本仓库目前未附加开源许可证。源代码公开可见不代表授权复制、分发、修改或商业使用。macFUSE、ntfs-3g 以及商业 NTFS 驱动分别受其自身许可证约束。
