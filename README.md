# 长夜孤城 · Nightwatch Citadel

暗黑水彩风 2D 兵种缝魂与即时战术守城独立游戏（**Godot 4.8 · GDScript · Windows & Android 离线横屏**）。

带着一座亡灵移动孤城穿过雾谷：在工坊里把蜘蛛丝囊、夜蝠双翼、巨人心脏与重铁甲片直接缝进小骷髅的骨架，看着外形与能力同步异变；在连续城墙与自由战场上像《Mindustry》一样框选、集火、撤退、抢占引魂台，走过四关十波分支远征，直面五位区域首领与无冕骨王。

![长夜孤城 V0.17.0 战场全景](https://github.com/Zhengzihui409/nightwatch-citadel/releases/download/v0.17.0/Nightwatch-0.17.0-Showcase-1920x1080.png)

---

## 下载试玩 · 第一章正式 Demo（V0.17.0）

- **[下载 Windows 单文件试玩版（Nightwatch-Field-0.17.0.exe）](https://github.com/Zhengzihui409/nightwatch-citadel/releases/download/v0.17.0/Nightwatch-Field-0.17.0.exe)** — 免安装双击即玩，内嵌全部美术与声效资源
- **[下载 Android 调试包（Nightwatch-Field-0.17.0-debug.apk）](https://github.com/Zhengzihui409/nightwatch-citadel/releases/download/v0.17.0/Nightwatch-Field-0.17.0-debug.apk)** — 支持 `arm64-v8a` 与 `x86_64`，供横屏设备与电脑模拟器试玩
- **[查看完整版本说明与校验清单（v0.17.0 Release）](https://github.com/Zhengzihui409/nightwatch-citadel/releases/tag/v0.17.0)**

![五首领天象与融合战斗演出](https://github.com/Zhengzihui409/nightwatch-citadel/releases/download/v0.17.0/v0170_full_juice_showcase.jpg)

---

## 核心特色

- **自由贴体缝魂（9 主体 × 13 器官）**：所有移植物直接与宿主骨骼结构贴合（替肋托心、开甲露心、多器官共生与免费外形变体），战场上所见即所得，同时改变移速、射程、控制、毒爆、吸血与分裂等战斗能力。
- **极简流畅的即时指挥（规则 17）**：取消繁琐编队面板，支持 PC 直接左键框选 / 右键下令与移动端左下「指挥」单指圈选；部队移动驻守时自动还击，双击强行疾走，点敌集火，跨整面城墙自由撤退换防；兵营只管集结旗与启停。
- **暗黑水彩绘本与夸张演出**：全套低饱和暗黑水彩城墙、拱桥、苔藓岩块与角色图集；配备 9 类器官触发特效、重击描边跳字、局部视觉顿帧、五首领天象异变、单批动态雾气/火星氛围，以及零外部音频的 22 kHz 多声部合成音效与四轨立体声景。
- **四关十波 Roguelike 远征**：3 位领主、3 套起手编组、2 次分支选路、巨兽驮城实时展示本局城建、遗物与随机事件、血肉熔炉蓝图、35 项图鉴与 8 枚勋章，首次通关解锁「血月试炼」。

---

## 快速上手

| 操作 | 键鼠（PC） | 触屏（Android） |
| --- | --- | --- |
| 选兵 | 左键点选 / 拖框圈选 / 双击同类 / `Shift` 增减 | 点左下「指挥」后单指拖框 / 点选 / 双击同类 |
| 移动驻守 / 疾走 | 右键空地（遇敌自动反击）/ 双击右键强行疾走 | 指挥态单点空地 / 双击空地强行疾走 |
| 集火 / 跨墙撤回 | 右键敌兵、首领、敌营 / 右键城墙内撤回 | 单点敌兵、首领、敌营 / 单点墙内或底部「撤回」 |
| 兵营集结点 | 点兵营后右键地图（或点「集结点」落旗） | 点兵营（或营卡旗标）→ 点「集结点」再点地图 |
| 移镜与缩放 | 中键拖动 / `WASD` / 滚轮 / 拖小地图 | 浏览态单指拖屏；指挥态双指缩放或拖小地图 |

1. 主城点 **「出征」** 进入雾谷，挑选领主、起手编组与开局器官。
2. 战斗中抢占中场 **引魂台** 可提升自然回灵 +25%，并在光环内持续回血、暂停衰败。
3. 波间招募新兵、处理遗骸并在 **缝魂工坊** 改造造物，走过四关十波击败无冕骨王。

---

## 从源码运行

1. 安装 **Godot 4.8 stable**（GL Compatibility，工程内已自带全部成品水彩纹理与子集字体，无需额外生成资源）。
2. 用 Godot 4.8 导入 [game/project.godot](game/project.godot)，等待首次资源导入完成后按 `F5` 启动（主场景 [game/army.tscn](game/army.tscn)）。
3. Windows 也可按 [docs/android.md](docs/android.md) 配置工具路径后直接运行 [Play.cmd](Play.cmd)。

---

## 验证范围与已知边界

- **导出源码**：游戏提交 `2e1058d`（标签 `milestone/v0.17.0-juice-atmosphere-audio`，正式发布标签 `v0.17.0`）。
- **自动化回归**：桌面 12 套无界面 `23,643` 项 + 5 套串行 OpenGL `2,439` 项，共 **26,082 项全通过**（0 失败、0 错误、0 警告）；双字体 `1,059` 字符零缺字；`1920×1080` 稳态 `62 draws` / 满屏爆发 `89 draws`。
- **双端验证**：Windows 单文件通过隔离环境 OpenGL + WASAPI 150 帧启动冒烟（0 错 0 警）；电脑 Android 模拟器 `Aigame_API36` 以全新普通守夜人局（无注档，种子 `1522070860`）实触打通四关十波（165 杀、城防 800/800）并验证双画幅触控、后台与强杀冷恢复。
- **未验证项**：实体 Android 手机、真机 ARM64 运行、物理扬声器听感、Android 血月十波全程与正式发布签名。

---

<details>
<summary>历史公开试玩版与开发文档导航</summary>

- **过往公开 Release**：[V0.15.3 水彩西墙与自由战场](https://github.com/Zhengzihui409/nightwatch-citadel/releases/tag/v0.15.3) · [V0.11.4 融合美术专项 D](https://github.com/Zhengzihui409/nightwatch-citadel/releases/tag/v0.11.4)
- **核心文档**：[开发手册](docs/handbook.md) · [当前进度与交接](docs/progress.md) · [玩法分册](docs/gameplay.md) · [技术架构](docs/architecture.md) · [视觉计划](docs/visual-plan.md) · [素材来源与许可](docs/assets.md) · [开发环境](docs/android.md) · [开发规范](AGENTS.md)
- **旧版 V0.5 归档**：历史双门版保留在 Git 标签 `archive/v0.5-s6`（`236da03`）。

</details>
