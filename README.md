<div align="center">

<h1>tinyNotch</h1>

<p><strong>给 MacBook 刘海做一次极简像素风装修</strong></p>
<p>A tiny, zero-dependency pixel-art cat living seamlessly in your MacBook notch.</p>

<p>
  <img alt="macOS 14+" src="https://img.shields.io/badge/macOS-14%2B-111111?style=flat-square&logo=apple&logoColor=white" />
  <img alt="Swift 6" src="https://img.shields.io/badge/Swift-6-F05138?style=flat-square&logo=swift&logoColor=white" />
  <img alt="Zero Dependencies" src="https://img.shields.io/badge/Dependencies-0-10B981?style=flat-square" />
  <img alt="MIT License" src="https://img.shields.io/badge/License-MIT-3B82F6?style=flat-square" />
</p>

<br />

<img src="docs/assets/hero-preview.png" alt="tinyNotch hero preview showing Mochi living seamlessly beside the MacBook notch" width="820" />

</div>

<br />

## 为什么做 tinyNotch？

MacBook 的物理刘海并不好看，而市面上的大多数刘海工具往往**太重、功能堆得太满**。
`tinyNotch` 只专注做好一件事：**安静、可爱、不打扰地把刘海“装修”起来**。

- **没有** 心情值、养成面板、喂食按钮
- **没有** 常驻菜单栏托盘图标（`MenuBarExtra`）或展开卡片
- **没有** 任何第三方依赖，纯原生 AppKit + `CALayer` 构建，极致轻量

---

## Mochi 的日常表情

<div align="center">
  <img src="docs/assets/mochi-states.png" alt="Mochi pixel-art states: Idle, Blink, Glance, Petted, Sleep" width="760" />

| 待机 `Idle` | 眨眼 `Blink` | 盯鼠标 `Glance` | 撸猫 `Petted` | 打盹 `Sleep` |
| :---: | :---: | :---: | :---: | :---: |
| 微微呼吸起伏 | 偶尔轻眨双眼 | 清醒时随指针看 | 划过冒出红心 | 安静 25s 后入睡 |

</div>

---

## 特性亮点

- **零缝贴合刘海**：从物理刘海单侧延伸出 **`38pt`** 纯黑耳朵（顶部凹角圆弧贴合 bezel，底部默认冗余 `1pt` 覆盖防止微缝），采用原始 `deviceRGB (0, 0, 0)` 输出。
- **克制自然的互动 & 微动作**：
  - **撸猫**：鼠标划过小猫，立刻切到 `^ ^` 笑眼 + 冒红心动画（带轻微弹性缩放，自动遵守系统“减弱动态效果”）。
  - **眼神跟随**：清醒时鼠标在附近活动（自动忽略堆叠在上方的外接屏），小猫会悄悄转向指针方向。
  - **随机微动作**：清醒安静时偶尔会**打哈欠**、**伸懒腰**、**缩回刘海探头**。
  - **自动睡觉**：安静 25 秒后自动闭眼打盹并降帧；远处移动鼠标不会吵醒，摸一下小猫才开心醒来。
- **3 种画风 · 5 套内置萌宠皮肤**（像素款保持 `.nearest` 逐帧；非像素款为 **实时 60/120 FPS 程序化高帧率丝滑渲染**）：
  - **像素萌系（`.nearest`）**：`Mochi`（奶油虎斑猫）、`Kuro`（金瞳小黑猫）、`Shiba`（豆眉小柴犬）
  - **现代矢量（60/120 FPS `CADisplayLink`）**：`Neko`（极简苹果风银白小猫，连续眼神追踪 + 呼吸/眨眼/微动作丝滑过渡）
  - **3D 黏土质感（60/120 FPS `CADisplayLink`）**：`Pudding`（三点布光软萌黏土小团子，Q 弹果冻挤压 + 飘浮高光爱心/Zzz，睡觉自动降帧省电）
- **苹果原生菜单（平时 0 图标、0 干扰）**：在小猫上 **右键点击** 或 **`⌥ Option + 左键`** 呼出真原生 macOS `NSMenu`（SF Symbols 图标 + 原生二级皮肤子菜单 + 自动归还前景 App 焦点），支持一键切换左/右侧、实时换肤、打开自定义皮肤目录、开机自启（`SMAppService`）、退出，所有选择自动持久化。
- **四指切桌面 & 全屏纹丝不动**：通过独立的 SkyLight overlay Space 将窗口脱离普通桌面层，四指左右滑动切换桌面与进出全屏都稳稳钉在物理刘海旁；**锁屏界面自动隐藏**。若系统符号不可用，会自动平滑回退到纯 AppKit 层级。
- **多屏与合盖降级**：优先附着在带物理刘海的内置显示屏；合盖或纯外接无刘海显示器时，自动降级为顶部居中的悬浮纯黑小胶囊。
- **零侵入透明点击**：`borderless` + `nonactivatingPanel`，不抢输入焦点；透明凹角区域通过 `hitTest` 透传，不影响点击菜单栏。

---

## 快速开始

### 直接下载 Release（推荐）

前往 [GitHub Releases](https://github.com/darkLordIceCream/tinyNotch/releases) 下载最新的 `TinyNotch-v0.1.3-macos-arm64.dmg`，将 `TinyNotch.app` 拖入 **Applications**。

> 当前构建为本地 ad-hoc 签名（未经过 Apple 公证），首次打开前若系统提示“无法验证开发者”，可执行一次：
>
> ```bash
> xattr -cr /Applications/TinyNotch.app && open /Applications/TinyNotch.app
> ```

### 从源码构建

#### 环境要求
- Apple Silicon MacBook，**macOS 14.0+**
- Swift 6 Command Line Tools（**无需安装 Xcode.app**）

#### 构建与运行

```bash
git clone https://github.com/darkLordIceCream/tinyNotch.git
cd tinyNotch

# 构建 Release 版本并打包 ad-hoc 签名 .app
./scripts/bundle-app.sh --release

# 启动（默认从刘海右侧探出）
open build/TinyNotch.app
```

### 切换到左侧探出

```bash
./scripts/stop.sh
TINYNOTCH_SIDE=left build/TinyNotch.app/Contents/MacOS/TinyNotchApp &
```

### 停止与自检

```bash
# 退出运行中的 TinyNotch
./scripts/stop.sh

# 运行完整验证（Swift Testing 单元测试 + 打包 + 真机 --self-check JSON）
./scripts/verify.sh
```

> **提示**：关于 LCD 屏幕黑位——软件侧已输出原始 `deviceRGB (0, 0, 0)`，但由于 IPS LCD 面板为全局背光，高亮度环境下纯黑像素与完全不透光的物理玻璃刘海之间仍可能存在轻微背光亮度差，属硬件物理特性。

---

## 自定义像素皮肤

`tinyNotch` 内置了可扩展的皮肤目录扫描机制。你可以把自己的皮肤放到：

```text
~/Library/Application Support/tinyNotch/Skins/<skin-id>/
├── pet.json
└── spritesheet.png
```

同 `id` 的用户皮肤会覆盖内置皮肤；如果自定义皮肤损坏或帧尺寸越界，应用会自动打日志并安全回退到内置 `mochi`。

`pet.json` 示例：

```json
{
  "id": "mochi",
  "name": "Mochi",
  "frameWidth": 20,
  "frameHeight": 20,
  "columns": 5,
  "pixelScale": 1.0,
  "animations": {
    "idle": { "frames": [0, 1], "fps": 1.8, "loop": true },
    "blink": { "frames": [2], "fps": 1.0, "loop": false },
    "glance_left": { "frames": [3], "fps": 1.0, "loop": true },
    "glance_right": { "frames": [4], "fps": 1.0, "loop": true },
    "glance_down_left": { "frames": [5], "fps": 1.0, "loop": true },
    "glance_down": { "frames": [6], "fps": 1.0, "loop": true },
    "glance_down_right": { "frames": [7], "fps": 1.0, "loop": true },
    "petted": { "frames": [8, 9], "fps": 4.5, "loop": true },
    "sleep": { "frames": [10, 11, 12], "fps": 1.2, "loop": true }
  }
}
```

---

## 架构概览

```text
tinyNotch/
├── Package.swift                       # Swift 6 / macOS 14+ 标准包描述
├── Sources/
│   ├── TinyNotchCore/                  # 纯 Swift 领域层（全量单元测试）
│   │   ├── Geometry/NotchGeometry.swift
│   │   ├── Pet/PetState.swift & PetStateMachine.swift
│   │   ├── Skin/SkinManifest.swift & SkinLoader.swift
│   │   └── Plugin/NotchPlugin.swift    # 零 UI 预留扩展协议
│   └── TinyNotchApp/                   # 原生 AppKit 宿主层
│       ├── AppMain.swift               # 无 Dock/托盘启动入口 & --self-check
│       ├── AppResources.swift
│       ├── Host/
│       │   ├── NotchPanel.swift
│       │   ├── NotchOverlaySpace.swift # SkyLight 独立 overlay Space
│       │   ├── NotchContentView.swift  # 纯黑凹角刘海绘制 & hitTest 透传
│       │   └── NotchWindowController.swift
│       ├── Views/
│       │   ├── SpriteSheetCache.swift
│       │   └── PetSpriteView.swift
│       └── Resources/Skins/mochi/      # 内置 Mochi 像素猫皮肤
├── Tests/TinyNotchCoreTests/           # Swift Testing 单元测试（21 tests）
├── docs/assets/                        # README 展示图
└── scripts/
    ├── generate-default-skin.py        # 纯 stdlib 生成 Mochi spritesheet
    ├── generate-readme-assets.py       # 纯 stdlib 生成 README 展示图
    ├── bundle-app.sh                   # 构建并 ad-hoc 签名 TinyNotch.app
    ├── verify.sh                       # 单元测试 + 打包 + --self-check
    └── stop.sh
```

---

## 路线图

- [x] **MVP**：无缝 `38pt` 纯黑刘海耳朵（含 `1pt` 冗余）、`Mochi` 像素猫、撸猫/盯鼠标/自动睡觉、SkyLight overlay Space 钉死（锁屏隐藏）、多屏/合盖胶囊降级、21/21 Swift Testing 测试
- [ ] **Phase 2**：更多可爱微动作（打哈欠、伸懒腰、探头/缩回）、更多像素萌宠皮肤（三花/黑猫/小柴犬）
- [ ] **Phase 3**：按需接入 `NotchPlugin` 协议（番茄钟 / AI 编程状态联动等）、Developer ID 签名公证

---

## License

[MIT License](LICENSE) © 2026 hanyuan
