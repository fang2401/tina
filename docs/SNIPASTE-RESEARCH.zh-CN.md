# Snipaste 调研与 Tina 截图、贴图路线

2026-12-13（上海） · 实用工具（Utilities） · Tina `dev` @ `11b83f7b6` · Snipaste for Mac 2.11.3 · [完整功能核对表](SNIPASTE-COVERAGE.zh-CN.md)

**建议立项，首版先让剪贴板内容一键变成桌面参考图。** 用户复制一段报错、设计稿或颜色值，按一次可配置的快捷键，就能边看边操作原应用。接着补齐多图显隐、缩略、误关恢复和截图直接贴出。选区精调单独交付，沿用现在松手即截的默认体验。

## 哪些操作最值得简化

| 任务 | Tina 当前路径 | 建议体验 | 优先原因 |
|---|---|---|---|
| 写代码时对照报错、做设计时对照色样 | 图片可从剪贴板打开编辑器再固定，文字和色值缺直接入口 | 复制后一次触发，原应用继续接收键盘输入，色卡可复制原值 | 涵盖截图以外的来源，可直接复用浮窗 |
| 对比多张页面，又要临时腾空桌面 | 可同时钉多张、拖动、调透明度或全部关闭 | 一键隐藏和还原，单图缩略、复位、误关找回 | 保留摆好的参考位置，减少反复截图 |
| 连续收集界面参考 | 每张通过快速预览或编辑器点选贴图 | 选择“直接贴图”或“复制并贴图”，不必逐次点预览 | 现有自动动作可扩展，失败可沿用恢复预览 |
| 制作等宽、像素准确的教程 | 松手后进入后续动作，偏一像素时需重新截或裁剪 | 选区松手后仍可调边、平移、明确提交，后续支持预设和元素吸附 | 直接减少重截，需保护录屏、OCR、滚动等共用入口 |
| 复用上次标注讲解动态页面 | 重复区域可重拍，编辑器能改当前图的标注 | 保留箭头和编号刷新底图，确认后导出 | 演示收益高，刷新后旧遮挡框容易错位，排在精调后 |

优先级按跨场景复用、减少的操作和实现风险排序。没有 Tina 用户频次统计、替代率或付费意愿数据。系统截图和预览可以覆盖截取、标注，Tina 已有滚动拼接、OCR、图片图层、背景、水印、聚光灯和暂存架。首版的替代标准是用户只用 Tina 就能完成“复制 → 常驻对照 → 临时收起 → 找回”。

## 覆盖范围与证据

[官网 Mac 下载页](https://zh.snipaste.com/download.html)和[更新日志](https://docs.snipaste.com/zh-cn/changelog)列出的 2.11.3 发布于 2026-01-18，与本机一致。2.11 于 2025-12-08 加入 Pro OCR 等能力，2.11.3 补充部分应用内快捷键定制与 OCR 接口。以[官方基础操作](https://docs.snipaste.com/zh-cn/getting-started)及[免费版与专业版对照](https://docs.snipaste.com/zh-cn/pro)为起点，交叉核对快捷键、技巧、配置、命令、FAQ、发布记录和安装包。只借鉴公开行为，按 Tina 架构原生实现。

| 统计口径 | 结果 |
|---|---|
| 功能核对范围 | 截屏 27 项、贴图 18 项、标注 24 项、其他 3 项、定制 6 项，共 78 项 |
| 上游授权标注 | 基础 24 项、Pro 51 项、两版范围不同 3 项。授权条款不参与计数 |
| Tina 按主要任务判定 | 已有 16 项、部分具备 25 项、未找到对应能力 33 项、平台或适用性另议 4 项 |

每项权重不同，例如“一键贴出多种内容”和“色板排序”各占一行。由此计算的百分比不能代表产品替代程度。[附表](SNIPASTE-COVERAGE.zh-CN.md)另记关闭与销毁、穿透解锁、窗口对齐、动画、断屏恢复、命令组合等跨条目操作。安装包与窗口存在已确认。系统锁屏阻止了 cua-driver 交互，未实测本机 Pro 权限和全部手势。

### 需要提前覆盖的失败场景

以下是 Snipaste 官方反馈库中的用户报告，用于生成 Tina 回归场景，根因和影响范围未经独立复现。

- [#3801](https://github.com/Snipaste/feedback/issues/3801) 提到显隐贴图后绘图应用失去焦点。后续用正在接受键盘输入的编辑器和绘图软件验证。
- [#3818](https://github.com/Snipaste/feedback/issues/3818) 提到 Spotlight 剪贴板历史遗漏截图。验证立即可读的 PNG/TIFF 和可选文件表示，在 Finder 与常用输入框各粘贴一次。
- [#3811](https://github.com/Snipaste/feedback/issues/3811) 提到识别期间缺乏结果反馈。Tina 应区分处理中、无结果、复制失败和已复制，避免提示成功时实际粘贴出旧值。
- [#3795](https://github.com/Snipaste/feedback/issues/3795) 描述通知横幅干扰窗口选择。选取失败时保持手动框选，避免扩大为意外的全屏截图。

Tina 仓库已有 [#109 窗口截图按应用名命名](https://github.com/zbl-jerry/tina/issues/109)、[#87 剪贴板收藏集合](https://github.com/zbl-jerry/tina/issues/87)和 [#18 实时窗口置顶](https://github.com/zbl-jerry/tina/issues/18)。命名工作跟进 #109。剪贴板集合管理保存的内容，贴图组管理当前窗口及布局，实时窗口置顶跟随源窗口变化。三者适合共享入口，各自保留生命周期。

## P0 首版拆分与验收

以下方案按改动规模分级。M 表示可在现有服务和一组界面内实现，L 涉及多个状态、事件或窗口，XL 需要独立原型验证。按顺序可分别发布，先以第 1、2 项作为可用的最小版本。

### 1. 一键贴出剪贴板内容 · M · P01、P18

在截图设置中增加“从剪贴板贴图”快捷键，命令栏和菜单面板提供同名入口，保留原有“打开剪贴板图片编辑”。初次不强占 F1、F3 或现有快捷键，注册失败可从菜单使用。剪贴板历史启用时，条目菜单另加“贴到屏幕”，直接传所选条目，避免先写回系统剪贴板。

- **输入顺序**。显式动作触发后，先检查可用类型和临时、保密等标记。遇到受保护内容立即终止读取。单个本地图片文件优先，其次为内嵌位图，再识别整段匹配的 HEX 或显式 RGB，最后按纯文本排版。歧义数字保留原文。多文件、非图片文件、只有 HTML 或远程图片 URL 的载荷先提示或显示可用纯文本，避免隐式读文件、联网或显示文件路径。
- **复用点**。[ScreenshotService](../Sources/Tina/Services/QuickTools/ScreenshotService.swift) 的 `openClipboardImage` 通过 `importImage` 进入编辑器。增加一个贴图完成回调，沿用 `GeneralPasteboardAccess`、[ScreenshotImageImport](../Sources/Tina/Services/QuickTools/ScreenshotImageImport.swift) 和异步解码。保留超过 6,000 像素长边时的缩小确认，额外为文本长度、渲染面积和窗口总像素设上限。文本使用系统排版，支持换行、中文和 Emoji，色卡附可复制的原值。
- **边界**。不要求先开启剪贴板历史，不启动轮询。复用 [ClipboardHistoryService](../Sources/Tina/Services/Clipboard/ClipboardHistoryService.swift) 读取前的敏感类型判断，不从剪贴板贴图动作调用新截图的 `route`。该动作本身不写截图历史、最近一次截图、暂存架或上传队列。已有剪贴板历史对原复制动作的处理仍遵循用户设置。
- **验收**。关闭剪贴板历史、未授予屏幕录制权限时，只要截图功能已安装，就应能用本地内容生成贴图。分别输入 PNG、Finder 图片、`#336699`、多行文本、空内容、受保护内容和损坏图像。前四种各生成一窗，后三种不给出错误内容。大图取消、读取中剪贴板变化或功能关闭时不产生迟到窗口。普通贴图不抢焦点，全程不改写剪贴板。现有超大图确认框会激活 Tina。缩小确认和取消两条路径都要测试焦点恢复。仅当 Tina 仍在前台且原应用还在运行时才切回，用户已主动切换应用时保留其选择。

### 2. 让参考图随时收起和找回 · L · P02、P04

[当前贴图控制器](../Sources/Tina/Services/QuickTools/ScreenshotPinController.swift)已用非激活式浮窗、等比拖边、跨 Spaces 显示、方向键、透明度菜单和 Option 点击解除穿透。控制器只持有活动窗口数组，`closeAll()` 会移除全部引用。建议保留窗口控制器，增加会话内的内容标识和展示状态，让窗口可以随时重建。

| 动作 | 建议保留的信息 | 验收条件 |
|---|---|---|
| 滚轮缩放、调透明度、复位 | 原始像素与 scale、当前窗口位置和倍率 | 指针下内容稳定，复位后复制尺寸不受显示缩放影响 |
| 缩略、展开 | 原图与展开前的窗口位置、尺寸 | 不重新采样覆盖原图，双击关闭的旧行为仍可用 |
| 全部隐藏、显示 | 隐藏前可见 ID、层级、透明度和穿透状态 | 操作两次恢复原集合，不复活本来关闭或其他组隐藏的图，不抢焦点 |
| 关闭、撤销关闭 | 只保留有数量和字节上限的会话队列，建议默认最近一张 | 恢复原图不重读剪贴板。被淘汰、销毁或退出后无法从队列恢复 |
| 销毁、清空 | 移除本功能的显示记录与恢复引用 | 批量销毁需确认，取消无变更。外部文件、系统剪贴板、原截图历史保持原样 |
| 穿透、重新交互 | 保留单窗穿透和 Option 点击解锁，在菜单栏新增“解除全部穿透” | 最后一张穿透图隐藏或关闭时撤销监听。显示后按需恢复，停用后无监听 |

首版会话只用内存。引入容量限制时同步实现第 3 项的失败处理，避免误报贴图成功。`cropping(to:)` 的小选区可能仍持有整屏数据。加入贴图或恢复队列前，先用 `ScreenshotSupport.independentImage` 为这类选区取得独立像素。复制失败时提示用户，保留当前预览，不把整屏引用放进队列。扩展[像素所有权测试](../Tests/ScreenshotCanvasModelTests.swift)，检查原帧可释放。独立持有的解码图像按 `bytesPerRow × height` 去重计量。超限先释放已关闭项，再提示用户处理活动图。按 4 字节每像素估算，一张 3840 × 2160 图约 31.6 MiB，另有渲染和缓存成本。演示时可从贴图菜单打开现有编辑器，编辑结果显式另贴或替换，取消保留旧图。

### 3. 截完直接贴图 · M · S01、O03

[默认动作](../Sources/Tina/Services/QuickTools/ScreenshotSupport.swift)目前为预览、保存、保存并复制、复制和编辑。[ScreenshotService](../Sources/Tina/Services/QuickTools/ScreenshotService.swift) 的 `presentPreview` 已能贴图，编辑器 `pin()` 调用 `exportImage(withBackdrop: false)`，保留标注，省略装饰背景，并保持编辑器打开。建议在 `runDefaultAction` 中增加“贴图”和“复制并贴图”，保留既有默认值、编辑器 ⌘P 和预览操作。把“贴图已完成”和“复制已完成”分别记录，沿用 `shouldRunBackgroundAutoCopy` 与失败恢复预览的决策路径。

**失败处理**。现有 `pin(image:scale:)` 无返回值，快速预览的贴图回调直接返回 `[.pin]` 表示成功并触发预览关闭。编辑器的贴图入口则在调用后执行 `markExported()`。增加内存上限后，所有贴图入口都要接收明确的成功或失败结果。窗口成功显示后才记录 `.pin` 或调用 `markExported()`。独立像素复制失败或超出预算时保留预览、编辑器未保存状态和原贴图，提示原因。重试只执行未完成的动作。

**验收**。注入内存不足和复制失败，验证未保存提醒仍有效，重试不重复贴图或改写已成功复制的内容。区域、窗口、光标所在屏的全屏捕获和滚动成品各只生成一张图。选“贴图”时独立自动复制偏好仍按原设置生效。“复制并贴图”最多写一次剪贴板。复制失败不撤销成功贴图。历史恢复和剪贴板导入不会重放自动保存、复制或上传。暂存架仍遵循既有偏好。

### 4. 可选的选区精调 · L · S01、S09

[统一入口](../Sources/Tina/Services/QuickTools/ScreenCaptureService.swift)共用截图、录屏、取色、识字、扫码、滚动六条路径。[选择器](../Sources/Tina/Services/QuickTools/ScreenshotSelectionController.swift)的 `mouseUp` 目前对有效拖框直接调用 `confirmRegion`。仅在普通区域截图且开启精调时，松手后停在调整状态，其他工具按现有语义执行。

- **交互**。拖边或角点调整范围，内部拖动平移。方向键逐物理像素移动，有明确焦点的边可逐像素调节。Enter 确认，首次 Esc 退回重选，再按退出。保留放大镜指针微调和空格平移。默认模式的 R 仍直接提交上次区域，精调模式下 R 仅恢复选区，等待确认。右键与双击动作另设可发现的提示。
- **实现**。把选区绑定到显示器、缩放率和当前捕获源。1×、2× 之间按物理像素换算，限制在目标屏，跨屏拼接另做。源刷新、显示器拔出、权限撤销或工具切换时丢弃失效选区与异步结果。未确认前避免走 `ScreenshotService.route`，其中 `recordScreenshot` 早于默认动作执行。
- **验收**。用合成棋盘在 1×、2× 各移动一像素，导出像素边界与预览一致。未提交时无历史、保存、复制或贴图副作用。混合缩放、负坐标显示器、取消、连按确认和切换到录屏后均无残留窗口或重复提交。

## 首版以后的顺序

| 阶段与规模 | 用户可见结果 | 依赖与验收重点 |
|---|---|---|
| P1 精确捕获 · L | 先加尺寸、比例、px/pt、命名预设，再加前台窗直截和可选的控件层级选择 | 依赖精调状态。前台窗口须在 Tina 面板激活前记录。辅助功能权限被拒、目标无响应或不可访问时回退到窗口或手动框选。不得记录控件文本 |
| P1 贴图编辑 · L | 原位换图、颜色卡编辑、取色、取回原文、旋转、翻转、裁剪、OCR 和扫码 | 复用 [ScreenTextService](../Sources/Tina/Services/QuickTools/ScreenTextService.swift)、[ColorSamplerService](../Sources/Tina/Services/QuickTools/ColorSamplerService.swift) 和现有编辑器。区分显示变换与导出像素，识别前明确是否使用已打码成品。按各自功能可用性开放入口 |
| P1 贴图组 · L | 分组切换、Solo、多选移动、批量关闭、吸附、找回屏幕外窗口 | 依赖稳定的内容标识。保存可见集合，显示器变更时允许找回。仅提供可经公开接口验证的 Spaces 行为。跨重启恢复另设开关，默认关，开启后提供清除入口、容量和到期策略 |
| P1 回放与底图更新 · XL | 选择器中回看旧图、在原区域重拍、保留标注刷新 | 只在有有效来源和坐标时允许重拍。首次做单次刷新，像素尺寸或屏幕变化需重新确认。旧打码区域须重新检查，确认前禁用自动输出。长按连续刷新待性能验收 |
| P1 标注 · L | 放大局部、折线、虚线、圆角、局部擦除、形状遮罩、文字背景、对象复制和旋转 | 扩展 [Annotation](../Sources/Tina/Services/QuickTools/ScreenshotSupport.swift)、[编辑器模型](../Sources/Tina/Services/QuickTools/ScreenshotEditorController.swift)及[渲染器](../Sources/Tina/Services/QuickTools/ScreenshotRenderer.swift)。预览、撤销、导出、贴图一致。放大镜采样不得露出已遮盖区域 |
| P2 演示及外观 · M–XL | 先做静态白板、调色板和更多笔尖，再评估透明白板、动画播放、灰度、反色、透明区命中 | 透明白板单独原型，确保退出操作始终可达。验证内存、持续刷新功耗、屏幕录制和全屏演示行为 |
| P2 命令与深度定制 · L | 应用排除、动作组合、触发角、可控的自动化入口 | 沿用 Tina 已有命令和快捷键管理。参数只允许明确的来源和输出，逐项验证授权。任意命令执行、联网取图和第三方 OCR 暂缓 |

## 落地时要守住的边界

1. **入口和权限**。按 [FeatureCatalog](../Sources/Tina/Core/FeatureCatalog.swift) 的 `.screenshot` 及 [FeatureRuntime](../Sources/Tina/App/FeatureRuntime.swift) 现有绑定扩展。检查 [菜单面板](../Sources/Tina/UI/MenuPanel/MenuPanelView.swift)、[命令栏](../Sources/Tina/Services/CommandBar/CommandBarCatalog.swift)、[快捷启动](../Sources/Tina/Services/QuickTools/QuickLauncherService.swift)、[环形菜单](../Sources/Tina/Services/RadialMenu/RadialMenuService.swift)、[刘海](../Sources/Tina/Services/Notch/NotchService.swift)、[暂存架](../Sources/Tina/UI/Shelf/ShelfTilesView.swift)、历史、全局热键和编辑器。普通屏幕捕获沿用录屏权限检查。本地贴图只读用户主动提供的内容，菜单和命令应独立判断可用性，避免被录屏授权提示挡住。快捷键纳入[统一暂停机制](../Sources/Tina/Services/ShortcutCapture.swift)。不得因为增加控件检测就给全部贴图强制添加辅助功能权限。
2. **退出和异步任务**。在 `syncWithPreferences` 中处理功能移除，`suspend()` 处理快捷键暂停，`teardownSurfaces()` 关闭编辑器、贴图等界面。新入口应在开始和异步回调时检查可用性与会话标识，防止停用又启用后旧解码结果重新显示。清理新注册的监听、任务、临时图和关闭队列。隐藏窗口不占用穿透监听。
3. **截图隔离**。[ScreenshotCapturePolicy](../Sources/Tina/Services/QuickTools/ScreenshotCapturePolicy.swift) 区分捕获过程中的控件与普通内容窗口。截图时贴图归入 `contentWindowIDs`，沿用“隐藏 Tina 窗口”的设置。录屏路径始终排除贴图和捕获控件。精调工具条归入捕获控件，始终排除。分别验证冻结、实时、全屏、滚动和录屏。
4. **历史与备份**。[RecentCaptureService](../Sources/Tina/Services/QuickTools/RecentCaptureService.swift) 与录屏共享最近列表。[容量策略](../Sources/Tina/Services/QuickTools/ScreenshotSupport.swift)最多列 12 条，截图预算 256 MiB，首张截图可超出预算。贴图恢复队列应独立计量。可移植的快捷键、精调开关和展示样式按 [Defaults](../Sources/Tina/Core/Defaults.swift) 注册并测试恢复。按 [SettingsBackupSupport](../Sources/Tina/Core/SettingsBackupSupport.swift) 排除图像、原文、来源路径、窗口位置、屏幕 ID、私密分组内容及会话状态。新文案覆盖全部 `AppLanguage`。
5. **默认本地处理**。延续[隐私约定](PRIVACY.md)。仅显示文本时不加载远程资源，二维码链接不自动打开。当前[项目说明](../README.zh-CN.md)已明确没有托管截图后端。贴图与刷新不隐式触发分享。保留现有滚动截图和本地识别，即使上游的实现或授权不同。

## 成本与取舍

| 约束 | 判断 | 依据与验证 |
|---|---|---|
| macOS 15 与 14 | 首版可行，待原生测试 | [Package.swift](../Package.swift) 最低 macOS 14。首版走已有 AppKit 浮窗与图像路径。两版均保留手动框选、静态贴图。不能可靠探测控件或管理桌面时隐藏相应增强项 |
| 原生和依赖 | 建议原生开发 | Swift、AppKit、Core Graphics 和已有识别服务即可覆盖首版。无需引入 Qt、第三方 SDK、私有 API、特权 helper 或系统扩展 |
| 包体 | 上游超出参考值，功能可独立实现 | Mac 通用 DMG 36,795,585 字节，超过项目调研的 30 MB 参考值。Tina 增量尚未实测，建议首版以压缩包增加不超过 1 MiB 为预算目标，只新增代码与本地化。用同架构、同构建配置的前后产物验证 |
| 重复性 | 增强已有功能 | 直接复用图像导入、捕获分发、最近捕获、浮窗和编辑器。优先补输入渠道和窗口操作 |
| 维护成本 | 首版中等，全量高 | 主要风险集中在共享选择器、焦点、异步取消、混合 DPI、打码和内存。跨重启留存、实时演示及自动化分别评审 |

**调研评分**按 1–5 分给出主观判断，越高越有利。上游产品价值 5，覆盖多种参考内容和窗口操作。Tina 增量收益 4，能省去编辑器中转。适配度 5，关键服务已存在。实现成本反向 3，多窗口管理与精调需扩展状态。风险反向 3，主要是内容残留和焦点干扰。结论为 **MVP**，先验证一次触发和多图管理。暂不移植 Windows 专用集成、上游授权系统及任意外部命令。

## 验证依据

本次只新增调研文档。在基线版本运行 `./build.sh --list-tests`、`./build.sh --test-suite=screenshots`（1,916 项检查）和 `./build.sh --test-suite=capture`（196 项检查）。结果描述基线行为，拟开发能力仍需新增测试。

| 后续改动 | 建议扩展的现有测试与原生验证 |
|---|---|
| 从剪贴板贴图 | [图像导入](../Tests/ScreenshotImageImportTests.swift)、[历史图片编辑](../Tests/ClipboardHistoryImageEditorTests.swift)、[剪贴板表示](../Tests/ScreenshotClipboardTests.swift)。实测无录屏权限、隐私标记和超大图片 |
| 贴图显隐 | [浮窗](../Tests/OverlayPanelTests.swift)外另加贴图状态转换测试。原生实测前台焦点、断屏、穿透恢复与停用释放 |
| 默认动作 | [自动复制](../Tests/ScreenshotAutoCopyTests.swift)、[自动暂存](../Tests/ScreenshotAutoShelfTests.swift)、[最近捕获](../Tests/RecentCaptureStoreTests.swift)。逐路注入失败和取消 |
| 选区和渲染 | [选区刷新](../Tests/ScreenshotSelectionRefreshTests.swift)、[附属窗口](../Tests/ScreenshotAttachedCaptureTests.swift)、[画布](../Tests/ScreenshotCanvasModelTests.swift)、[截图行为](../Tests/ScreenshotFeatureTests.swift)。补充混合缩放、跨工具取消和隐私遮挡像素断言 |

实现阶段按[工程验证指南](DEVELOPMENT.md)补跑对应套件、偏好备份与本地化测试、`./build.sh --dev` 和暂存应用的 `--selftest`，再用合成内容做原生验收。
