# 长夜孤城

带着一座亡灵城穿过雾谷。开局挑选器官，在工坊给骷髅接上蝠翼，或让前排长出能缠住敌人的蛛丝。战斗中，敌人会从不同方向逼近城墙。你可以把同一队兵撤回城内，沿街换防，再从另一段城墙冲出去。

## V0.17.0 · 暗黑童话表现力、水彩桥石与立体声景版

本机试玩入口：`build/verify-v0.17.0/package/Nightwatch-Field-0.17.0.exe` 与 `build/verify-v0.17.0/package/Nightwatch-Field-0.17.0-debug.apk`（`org.aigame.nightwatch.army.field170`、`versionCode=25`）。图文录像总览见 `build/verify-v0.17.0/index.html`、全景原图 `build/verify-v0.17.0/Nightwatch-0.17.0-Showcase-1920x1080.png`、完整验收与校验见 `REPORT.md` 与 `SHA256SUMS.txt`。导出源提交 `2e1058d`（标签 `milestone/v0.17.0-juice-atmosphere-audio`），沿用 V0.16.0 类 Mindustry 规则 17（`sim`/`data` 相对 V0.16.0 零差异），全面强化战斗特效、五首领环境前兆、东侧水彩拱桥与苔藓岩块、活态飘雾火星与多声道立体声景。

## V0.16.0 · 类 Mindustry 极简指挥与界面重构（上版回退）

本机试玩入口：`build/verify-v0.16.0/package/Nightwatch-Field-0.16.0.exe` 与 `build/verify-v0.16.0/package/Nightwatch-Field-0.16.0-debug.apk`（`org.aigame.nightwatch.army.field160`、`versionCode=24`）。图文录像总览见 `build/verify-v0.16.0/index.html`、原图 `build/verify-v0.16.0/Nightwatch-0.16.0-Command-1920x1080.png`、完整验收与校验见 `REPORT.md` 与 `SHA256SUMS.txt`。导出源提交 `4103017`（标签 `milestone/v0.16.0-mindustry-command`），新局默认启用 **规则 17**，旧存档按原规则兼容。

### 快速上手（规则 17）

1. **圈谁控谁**：PC 端直接左键点选/拖框圈选部队（双击选同屏同类，`Shift` 增减）；触屏端点击左下角 **「指挥」** 开关后单指直接拖框圈选（点友军或兵营卡也会自动进入指挥态）。
2. **点哪打哪、挨打必还手**：右键/轻点墙外空地移动并驻守（途中与到达后遇敌或被攻击自动反击）；双击空地强行疾走转移；点敌兵/首领/敌营直接集火（红框准星）；点城墙内空地或点底部「撤回」强制跨墙撤回城内。
3. **兵营只管集结点与开关**：点城内兵营或兵营卡旗标打开精简浮条（`集结点` / `暂停` / `升级` / 空闲换产），在地图任意处插集结旗即可让新兵自动出门奔赴前线（默认城门外，零操作也可自动接战）。
4. **占领引魂台**：夺取中场引魂台后自然回灵 +25%，并在光环内持续回血、暂停衰败。

| 操作 | 键鼠（PC） | 触屏（Android） |
| --- | --- | --- |
| 选兵 | 左键点选 / 直接拖框 / 双击同类 / `Shift` 增减 | 点左下「指挥」后单指直接拖框 / 单点 / 双击同类 |
| 移动驻守 / 疾走 | 右键空地（自动反击）/ 双击右键强行疾走 | 指挥态单点空地 / 双击空地强行疾走 |
| 集火 / 撤回 | 右键敌兵、首领、敌营 / 右键城墙内撤回 | 单点敌兵、首领、敌营 / 单点墙内或底部「撤回」 |
| 兵营集结点 | 点兵营后右键地图（或点「集结点」落旗） | 点兵营（或营卡旗标）→ 点「集结点」再点地图 |
| 移镜、缩放 | 中键拖动 / `WASD` / 滚轮 / 拖小地图 | 浏览态单指拖屏；指挥态双指拖缩或拖小地图 |

## V0.15.3 · 水彩西墙与自由战场（上版回退）

**[下载 Windows 试玩版](https://github.com/Zhengzihui409/aigame/releases/download/v0.15.3/Nightwatch-Field-0.15.3.exe)**　·　[查看战场原图](https://github.com/Zhengzihui409/aigame/releases/download/v0.15.3/Nightwatch-0.15.3-Wall-1920x1080.png)　·　[版本说明与全部附件](https://github.com/Zhengzihui409/aigame/releases/tag/v0.15.3)

Windows 版为单个 EXE，内含游戏资源。开发期的 [Android 调试包](https://github.com/Zhengzihui409/aigame/releases/download/v0.15.3/Nightwatch-Field-0.15.3-debug.apk) 供电脑模拟器测试。各版本独立存档，旧局请用对应版本继续。上一次公开试玩版为 [V0.11.4](https://github.com/Zhengzihui409/aigame/releases/tag/v0.11.4)。

### 第一次守城

1. 在主城选择「出征」，进入雾谷。选好领主和起手兵种，从三件器官里挑一件。可以立刻融合，也可以留着等下一批新兵。
2. 开战前先看小地图的来敌方向。让一座兵营防住侧翼，另一座守住正面。整面城墙共用耐久，敌军能在任意位置攻墙。
3. 战中点兵营头像选中已经出城的士兵，点右侧图标改变后续出兵。点小地图警报移到受击处，选中的部队会保留。
4. 波间招募、回城经营、改造兵种。走过四关十波，击败无冕骨王，首次通关可解锁血月试炼。

| 操作 | 键鼠 | 触屏 |
| --- | --- | --- |
| 选兵 | 左键点选或拖框 | 点选或按住空地拖框 |
| 移动、集火 | 右击地面或敌人 | 点地面或敌人 |
| 沿途迎敌 | Ctrl + 右键 | 长按目的地 |
| 移镜、缩放 | 中键拖动或 WASD，滚轮缩放 | 单指拖动，双指缩放 |

### 从源码启动

用 Godot 4.8 stable 导入 [game/project.godot](game/project.godot)，首次导入资源后按 F5。Windows 也可按[环境说明](docs/android.md)配置后运行 [Play.cmd](Play.cmd)。游戏所需的成品纹理已入库，无需重新生成美术素材。

发布标签为 `v0.15.3`。已验收的双端包从 `6d0d9b9` 导出，后续只更新文档。电脑 Android 模拟器已完成普通难度四关十波，实体手机表现尚未验证。详见[验证记录](docs/progress.md)。

<details>
<summary>历次开发版与回退记录</summary>

以下为开发期归档。文中的 `build/` 路径位于开发机，历史操作说明对应各自的版本。

## V0.15.2 西墙南墩修正版（上版回退）

双击原工作区的 `build/rampart-20261218/pier-fix/package/Nightwatch-Field-0.15.2.exe`。在雾谷向南移镜，滚轮缩到最远，可同屏看到门楼、攻城兵和整座石墩。模拟器实战原图为 `build/rampart-20261218/pier-fix/Nightwatch-0.15.2-Wall-1920x1080.png`，同目录有 `REPORT.md` 和 `SHA256SUMS.txt`。

本树用 Godot 4.8 stable 打开 [game/project.godot](game/project.godot) 按 F5。游戏提交 `f38dba1`，规则 16，存档独立。旧局请用对应版本继续。

## V0.15.1 西墙复查版

本机双击原工作区的 `build/rampart-20261218/package/Nightwatch-Field-0.15.1.exe`。原图 `build/rampart-20261218/Nightwatch-0.15.1-Wall-1920x1080.png`，同目录有 `REPORT.md`。进入战场后向南移镜，滚轮缩小，可同屏检查门楼、中段和临水基座。复查版使用独立存档。全线攻防旧墙对照包在 `build/nightwatch-v015-20261218/join/Nightwatch-Field-0.15.0.exe`，旧局仍用原包。

旧图源码提交为 `e839b2b`。该版南岸最下端有一处脚点与石墩外缘重叠，见[复验记录](docs/progress.md)。

## V0.15.0 全线攻防 · 纵墙重做前基线

本机双击原工作区的 `build/nightwatch-v015-20261218/join/Nightwatch-Field-0.15.0.exe`。同目录的 `index.html` 可看实战、原速录像与同档对照，验收边界见 `REPORT.md`。游戏提交 `31ef2b4`，新局按规则 16 独立保存。续旧局仍请打开对应旧版。

雾谷启程自选已解锁的领主与编组，三件器官选一。首波先看小地图的来敌箭头。点侧翼箭头侦察，选骷髅营的盾，移到同侧墙外点地确认，另一营留守中央。两营都守中央会漏掉侧翼。战中按住空地拖框，点墙内街道撤回。沿墙移动镜头，依次点内街和另一处墙外空地，同一组选兵会转移再出击。鼠标左拖选兵、右键下令。点墙上的警报定位现场，顶栏切换城内与前线。

本版保留旧墙外观，供纵墙重做对照。详见[阶段交接](docs/progress.md)和[连续通行](docs/field-command.md#己方全线自由进出)。

## V0.14.0 启程与指挥

本机双击 `build/nightwatch-v014-20261218/join/Nightwatch-Field-0.14.0.exe`。同目录的 `index.html` 有双幅截图和原速录像，`REPORT.md` 说明验收范围。独立分支 `Zhengzihui409/night14-join`，最终游戏 `736d432`，含进度 `1a3ec1e`。本机各版存档分开，续旧局请打开对应版本。

主城出征，选雾谷。在地图下方切换已解锁的领主和编组，启程后选一件器官。确认入库后可留用，也可去工坊融合。战中点营卡左侧选该营在场士兵，右侧改下一批兵的去向。拖小地图看别处，选区保持不变。

- 鼠标左键点选或拖框，右击地面移动、右击敌人集火，Ctrl 加右键沿途迎敌。中键或 WASD 移镜，滚轮缩放，数字 1～4 选队。
- 触屏按住空地拖框，点敌人集火，点地面移动，长按目的地沿途迎敌。双指缩放。

## V0.13.1 自由战场回退版

本机双击 `build/free-field-20261218/perf/Nightwatch-Field-0.13.1.exe`。独立分支 `Zhengzihui409/field-final`，游戏提交 `3130948`。同目录的 `index.html` 可看镜头与终战录像，`REPORT.md` 和[自由战场验收记录](docs/open-field.md)说明实测范围。

各版本使用独立存档。继续 V0.13.0 旧局请打开 `build/free-field-20261218/final/Nightwatch-Field-0.13.0.exe`。原工作区的 [Play.cmd](Play.cmd) 仍启动 V0.11.4。

进雾谷后点兵营选出门行为，默认守门。横划出城，拖动镜头侦察，点号角开战。按住空地再拖框选兵，轻点地面赶路，长按目的地沿途迎敌，点敌人集火。移镜和发令都会保留选中，点叉取消。用双人图标保存队伍，下波到齐自动出城，也可提前派出已到的人。

## V0.12.0 双路指挥对照版

本机试玩请双击 `build/night-rts-20261218/join/Nightwatch-RTS-0.12.0.exe`。同目录 `index.html` 有画面对照，`REPORT.md` 有验收记录。候选版源码在独立分支 `Zhengzihui409/rts-join`，使用独立存档目录。原工作区的 [Play.cmd](Play.cmd) 仍启动 V0.11.4。

第一波可先点兵营设置储备、优先级，再到战场侦察并拖旗部署。战中点军旗拆出一支机动队，点左上领主头像按住地面瞄准。精确操作时速度降至 0.35×，松手恢复，确认施放才消耗次数。暂停菜单可关闭减速辅助。详见[并行升级与验收](docs/parallel-upgrade.md)。

## V0.11.4 归档

**V0.11.4 · 第一章「雾谷」融合美术专项 D 与战场精修版**　离线横屏、暗黑非像素 2D。带着一座亡灵城穿过雾谷，给骷髅缝上蛛丝，或让骨弓手长出狼牙。每局从六处关卡中走过四关十波，最后迎战无冕骨王。

### V0.11.4 试玩入口

- **Windows 单文件**　在 GitHub Releases（`v0.11.4`）下载或双击本机 `build/verify-v0.11.4/Nightwatch-Army-V0.11.4.exe` 即可进入主城。游戏资源已内嵌。
- **源码运行**　配置好 [Godot 4.8 工具目录](docs/android.md) 后双击 [Play.cmd](Play.cmd)，也可以在 Godot 4.8 打开 [game/project.godot](game/project.godot) 按 F5。主场景为 [army.tscn](game/army.tscn)。
- **电脑 Android 模拟器**　GitHub Releases（`v0.11.4`）及本机同一验收目录存放 `Nightwatch-Army-V0.11.4-debug.apk`（本机另含 `REPORT.md`）。包名 `org.aigame.nightwatch.army`，版本 0.11.4（15），支持 arm64-v8a 与 x86_64。构建产物不纳入 Git 源码树，历史各版包（`verify-v10-final`、`verify-v11-art`、`verify-v0.11.1`、`verify-v0.11.2`、`verify-v0.11.3`）留在本机供对比与回退。

### V0.11.4 第一次远征

1. 在主城点「出征」，选「雾谷 → 启程远征」。默认由孤城守夜人带骷髅和蜘蛛出战。领主大厅可分别选择领主与起手。其余四章仅供预览。
2. 从城内整备开始，点兵营换兵或切换出兵方向，右划到战场侦察上下路。兵营自动出兵，战中能跨路调兵，选兵后点己方控制区可花灵力召援。向左拖进城，时间降至 0.25×，可以建营、升级、修门、换产。右划或点告警回防。
3. 波后免费招募，遗骸可复活、提取器官、寄存或放弃换金。在工坊选择主体和材料，确认缝魂后，新造物随下一批出战。留意确认前显示的消耗和超载代价。
4. 第 1、4、6、8 胜后选遗物，最多带四件。第 2、5、7 胜后遇事件，第 2、5、8 胜后选路迁城。可先收起选择查看城建与侦察，点右上入口重开。直接出征会跳过待选项。

| 波次 | 关卡与目标 |
| --- | --- |
| 1–2 | 荒废哨站。扩营或升级大厅，给后续建造留块空地。 |
| 3–5 | 饿狼峡谷或腐化蛛巢。第 4 波可选稳健前锋或猎器官强袭，强袭获胜多 6 金并保底掉落遗骸。击败噬月狼王或毒巢蛛后，再得 8 金和血肉熔炉蓝图。 |
| 6–8 | 黑铁要塞第 7 波须在 75 秒内破垒，亡者墓园则须守住城门 55 秒，敌营有结界。击败黑铁巨像或墓园巫妖多得 10 金。熔炉可在整备或战中建造、升级，己方战亡时回灵。 |
| 9–10 | 无冕王陵。盯住骨王所在路，半血时留意血月狂怒、双路禁卫和重锤红圈。击败骨王即通关。 |

首次通关后，世界地图会为雾谷加冕，并开放血月试炼。血月敌军威胁预算和首领生命各提高 20%，大厅与矿场收入提高 15%。纪念碑显示 8 枚勋章和最近 30 局战绩，可沿用种子、难度、领主和起手再战。缝魂工坊可回看造物，万灵图鉴收录 9 个兵种、13 种器官和 13 种敌军，阶段首领在敌军第二页。

整备、领奖、选路或暂停时可回主城。点「继续征程」回到原阶段，战斗续玩时先暂停。另开新局会提示覆盖未完进度。单局 `user://army-fog-campaign.save` 与长期档案 `user://army-meta-profile-profile.save` 独立保存，旧版经典五波可续玩或再战。

### V0.11.4 验证范围

当时的交付基线为 V0.11.4（`7802c2a`，里程碑 `milestone/v0.11.4-fusion-plan-d-fixes`），玩法与存档沿用 V0.10（`game/army/sim` 与 `game/army/data` 相对 `ce4e6d9` 零差异）。已完成桌面 16 套 68,063 项 + 18 组矩阵全量回归、108 组单件实绘覆盖、六项修复复测与三组免费外形同种子等价验证；并在电脑模拟器 `Aigame_API36` 双画幅（1280×720 / 1600×720）通过无注档首波、12 组冷启、V0.11.3/经典五波旧档续玩、第 6/7/9 波 422 帧零建筑重叠及两段原速 1× 实录（完整四关十波沿用 V0.11.3 `934bd5e` 无注档通关基线）。模拟器无录屏 ABBA 性能对比观察到中位 FPS 43.5→35，已作为性能风险单列记录。未验证实体手机、真机 ARM64 运行与物理扬声器。详见[进度与交接](docs/progress.md)、[融合覆盖表](docs/fusion-coverage.md)与本机 `build/verify-v0.11.4/REPORT.md`。

**历史对照**　V0.11.4 已完成独立新档十波复审。详见本机 `build/review-v114-7802c2a/index.html`。V0.12.0 合版测试范围见[进度与交接](docs/progress.md)。

</details>

## 文档导航

先读[开发手册](docs/handbook.md)与[当前进度](docs/progress.md)。所有界面按[开发规范](AGENTS.md)精简，合成示例见[视觉计划](docs/visual-plan.md)。

| 想解决的问题 | 阅读入口 |
| --- | --- |
| 当前做到哪一步、验收数据与下一步计划 | [当前进度与交接](docs/progress.md) |
| 核心玩法、双资源与十波远征 | [开发手册](docs/handbook.md) · [玩法分册](docs/gameplay.md) |
| 局外主城、缝魂录、战绩与横向解锁 | [局外系统与分期](docs/game-shell-plan.md) |
| 十波遗物、事件与选敌排期 | [遗物与局内随机事件](docs/relics-events.md) |
| 战线、出兵、存档与数据架构 | [技术分册](docs/architecture.md) |
| 美术风格与界面精简规范 | [美术分册](docs/art.md) · [视觉计划](docs/visual-plan.md) · [游戏外壳计划](docs/game-shell-plan.md) |
| 试玩记录与重开决策归档 | [试玩与纸面对照](docs/playtest.md) · [重开评估](docs/restart.md) |

## 旧版 V0.5 归档

旧版双门守城（V0.5 + S6 视觉与外壳终版）已从本目录彻底剥离，完整备用副本位于独立目录 `D:\aigame-v0.5`，并在 Git 中保留归档标签 `archive/v0.5-s6`（提交 `236da03`）。

查阅旧版[交接索引](docs/progress.md#各版本验收记录)时，历史路径按对应标签解释。以下命令直接读取归档，保留当前工作区。

```powershell
git show archive/v0.5-s6:README.md
git show archive/v0.5-s6:docs/progress.md
git show archive/v0.5-s6:docs/playtest.md
git show archive/v0.5-s6:design/s1/README.md
```

## 协作与环境

接手时按 [AGENTS.md](AGENTS.md) 核实工作区、版本和授权范围。目标平台为横屏离线 Android 独立应用，开发期 Android 验收优先在电脑模拟器上完成。

[开发环境](docs/android.md) · [素材来源与许可](docs/assets.md) · [玩法提案](.github/ISSUE_TEMPLATE/gameplay.md) · [缺陷报告](.github/ISSUE_TEMPLATE/bug.md) · [合并请求模板](.github/pull_request_template.md)
