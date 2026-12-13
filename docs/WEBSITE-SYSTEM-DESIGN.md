# Tina 官网系统设计

| 项目 | 内容 |
| --- | --- |
| 状态 | v0.2 评审稿，2026-12-13。下文的目录、工具、工作流和预算均为拟议设计 |
| 需求 | [Tina 官网 PRD](WEBSITE-PRD.md)，WEB-01 至 WEB-18 |
| 基准样本 | [v3.18.1](https://github.com/zbl-jerry/tina/releases/tag/v3.18.1)，构建号 132，提交 `b95b133e19415e831457868ee29aaf359c0ce02e` |
| 范围 | 同一网站版本交付多语言产品站、完整模拟桌面、六个演示、使用指南应用及更新流程 |

## 1. 核心决策

**每次构建固定两个输入，一个是官网代码提交，一个是已发布的 Tina 标签及其提交。** 前者决定页面和交互，后者决定产品事实。功能目录、兼容性、指南适用范围、更新日志和安装包共用一份版本记录。网页没有自建后端、数据库或运行时 GitHub API 依赖。

| 决策 | 采用方式 | 收益与代价 |
| --- | --- | --- |
| 页面 | Astro 静态输出，TypeScript 校验输入，CSS 变量与模块化样式 | 产品文案、目录和下载在 HTML 中直接可读。内容变化需要重新构建 |
| 桌面 | 首页小交互使用原生脚本，模拟桌面由 React 管理窗口，按功能动态导入 | 多个窗口可以共存，首页无需桌面运行时。两端共享纯函数和样例 |
| 状态与动效 | 每个桌面实例拥有一个内存 Store，用 React Context 和 reducer 分离窗口、功能与教程状态。CSS 过渡配合浏览器动画 API | 多窗口共享音量和偏好，切换应用保留现场。集中处理关闭、暂停和重置 |
| 使用指南 | 一份 Markdown 内容同时生成静态文章、搜索索引与桌面应用读取的结构化内容 | 修订一次可覆盖两种入口。构建时检查文章与功能、教程和演示的对应关系 |
| 发布 | GitHub Actions 生成静态文件，GitHub Pages 托管，GitHub Releases 分发 DMG | 减少运维，链接和构建需覆盖项目子路径。没有服务端动态重定向 |
| 数据 | macOS 导出版本快照，网站构建只消费通过校验的 JSON 与维护者文案 | 普通网页开发无需编译 Swift。新增功能需要补齐文案与条件说明 |

上游的[启动入口](https://vorssaint.com/js/main.js)、[功能目录](https://vorssaint.com/js/core/catalog.js)和[演示加载器](https://vorssaint.com/js/demos/demos.js)提供了交互参考。Tina 自行实现组件、图标和示例。按 [Astro 的局部交互模型](https://docs.astro.build/en/concepts/islands/)划分运行时边界。

## 2. 系统边界与数据流

```mermaid
flowchart TD
    R["GitHub 稳定版与资产"] --> V["校验标签、提交与版本"]
    T["对应标签的 Tina 源码"] --> V
    V --> E["macOS 导出器"]
    E --> S["已审阅的版本快照"]
    S --> B["内容合并与构建校验"]
    C["多语言说明、权限条件、示例数据"] --> B
    R --> D["构建时校验下载链接"]
    D --> B
    B --> A["Astro 静态构建"]
    A --> P["GitHub Pages"]
    P --> H["HTML、CSS 和同源素材"]
    H --> I["桌面、窗口管理与共享状态"]
    I --> J["六个交互场景"]
    I --> K["使用指南窗口"]
    M["指南和教程 Markdown"] --> B
    A --> N["可索引文章、搜索索引和文章数据"]
    N --> P
    H --> G["用户点击后前往 GitHub 下载"]
```

**仓库布局** 沿用 [Tina 的分支约定](AGENT-GUIDE.md#branches-and-reviews)，官网开发和评审进入 `dev`。`main` 保持上游镜像。网页工具链限定在 `website/`，普通应用构建与自测无需 Node，网站依赖不进入应用包。

```text
website/
  astro.config.ts              站点地址、基础路径和静态输出配置
  package.json  package-lock.json
  data/release.json            当前已审阅的版本、标签、提交和发行声明
  data/catalog.json            对应该版本的有序分组、功能与预设
  data/notes.json              对应标签内已经发布的多语言更新记录
  content/                     多语言推广文案、别名、权限条件和素材清单
  scripts/                     准备快照、校验、下载解析与链接检查
  content/guide/               按语言与文章 ID 组织说明、教程和排障内容
  content/changes/             按版本保存受影响功能、核对结果及迁移记录
  src/pages/                   各语言的静态入口、单篇教程和 404
  src/desktop/                 窗口、菜单栏、Dock、共享状态和键盘焦点
  src/desktop/apps/guide/      使用指南、搜索、阅读历史和跟做面板
  src/components/              导航、目录、下载卡、静态场景说明
  src/demos/                   场景注册表、状态转换、样例与视图
  src/lib/                     数据类型、路径和本地搜索
  src/styles/  public/          设计变量、自有图片与图标
  tests/                       固定样本、组件测试、端到端测试
Tools/ExportWebsiteData.swift  独立导出入口
.github/workflows/website.yml  预览验证、构建和部署
.github/workflows/website-sync.yml  发版检测、定时对账和候选快照
```

## 3. 原生数据与网页内容的分工

### 3.1 提取哪些数据

| 事实 | 权威来源 | 处理规则 |
| --- | --- | --- |
| 版本、构建号、最低系统 | 标签内的 [Info.plist](../Resources/Info.plist) | 交叉检查标签和版本。芯片要求、签名、公证状态按该版发布说明独立核对 |
| ID、组别、顺序、Beta | [FeatureCatalog.swift](../Sources/Tina/Core/FeatureCatalog.swift) | 遍历 `FeatureGroup.allCases` 和 `AppFeature.features(in:)`，用 `rawValue` 作稳定键。分组以 `group` 的计算结果为准 |
| 预设 | [FeaturePresets.swift](../Sources/Tina/Core/FeaturePresets.swift) | 按功能目录顺序输出集合。样本只有 `essential`、`windows`、`battery`，体验时显示实际增删项 |
| 各语言名称 | [FeatureHubSettings.swift](../Sources/Tina/UI/Settings/FeatureHubSettings.swift#L1203) 与 [Localization.swift](../Sources/Tina/Core/Localization.swift) | 遍历 `AppLanguage.allCases`，按每种语言显式传入 `Strings.localized` 结果、对应 hub 与 language，调用 `hubTitle`。官网简介和别名单独编辑 |
| 权限 | [权限指南](PERMISSIONS.md)、各功能说明及 `AppFeature.permissions` | 原生枚举仅提供核对线索。网页按具体操作说明条件、可选授权和降级路径 |
| 更新日志 | [CHANGELOG.md](../CHANGELOG.md)、[ReleaseNotes.swift](../Sources/Tina/Core/ReleaseNotes.swift)、[中文翻译](../Sources/Tina/Core/ReleaseNoteLocalizations.swift) | 显式传入标签内的日志文本，按已发布版本解析，中文复用现有标题和条目翻译 |
| 下载地址 | [GitHub Releases](https://github.com/zbl-jerry/tina/releases) | 仅解析 Tina 仓库当前快照对应的稳定发布及唯一匹配资产 |

### 3.2 快照生成和更新

1. 维护者发布应用后，准备任务查询 [GitHub 最新正式发布](https://docs.github.com/en/rest/releases/releases#get-the-latest-release)，也可显式指定已发布标签重建。读取 `tag_name`，把标签解析到实际 commit，固定完整 SHA。忽略草稿和预发布，不用可移动的分支名替代提交。
2. 在临时隔离目录检出该提交，校验 `vX.Y.Z`、plist 版本和对应日志标题。导出工具来自已审阅的官网代码。使用[原生构建](../build.sh)相同的 Swift 源文件集、SDK、C 模块和链接参数，排除 [main.swift](../Sources/Tina/main.swift)，换成独立导出入口。只在 macOS 的准备任务做这一步。
3. 导出器读取显式指定的文件和静态定义，不启动应用、注册偏好、加载本机配置或请求权限。标题传入指定语言，避免使用依赖全局语言和运行环境的 `hubDescription`。从干净环境连续导出两次，结果逐字节一致。禁止用正则表达式解析 Swift 分支来生成生产目录。
4. 对比上一次快照，列出增删 ID、分组、权限、Beta 与文案变化。新增项要求补齐各语言摘要、说明与条件，删除项检查旧链接、别名和演示映射。维护者把三个 JSON 文件、发行声明和对应文案在同一 PR 中更新，校验通过后合入 `dev`。
5. 网站构建读取已审阅快照。发布新应用到内容合入期间，官网保持明确的旧版本号，另提供「查看所有发布」。自动检查报告版本差距。日常 CSS 或文案变更无需重新导出。候选更新和审阅方式见[维护流程](#maintenance)。

首个接入检查点是用 v3.18.1 编译独立入口并验证标题语言、日志翻译、组件依赖和输出稳定性。当前仓库还没有该工具。如果标签代码与导出器不兼容，停止快照升级并保留上次结果，禁止混入 `dev` 的应用数据。

### 3.3 数据契约

每个快照文件记录相同的 `schemaVersion`、`tag`、`sourceCommit`。构建阶段校验 JSON 的实际值，TypeScript 声明只用于开发期。下面是输入与派生对象的关键字段。

```ts
type Locale = 'zh-Hans' | 'zh-TW' | 'zh-HK' | 'en-US' | 'pt-BR'
  | 'tr' | 'ru' | 'es' | 'sk' | 'de' | 'fr' | 'it' | 'ja' | 'ko' | 'uk'
type Copy = Record<Locale, string>
type Scene = 'organizer' | 'captions' | 'window-groups' | 'island' | 'mixer' | 'presets'
type Stamp = { schemaVersion: 1, tag: string, sourceCommit: string }
type Release = Stamp & {
  version: string, build: string, minimumOS: string, hardware: Copy,
  signingNotice: Copy, releaseURL: string, assetName: string
}
type Feature = {
  id: string, group: string, title: Copy, beta: boolean,
  catalogPermissions: string[]
}
type Catalog = Stamp & {
  groups: { id: string, title: Copy }[], features: Feature[],
  presets: { id: string, featureIds: string[] }[]
}
type Content = {
  summary: Copy, aliases: string[], scene?: Scene, guideId: string, requirements: Copy[],
  permissions: { operation: Copy, grants: string[], fallback: Copy }[]
}
type Guide = {
  id: string, locale: Locale, kind: 'start' | 'reference' | 'tutorial' | 'troubleshooting',
  title: string, featureIds: string[], scene?: Scene, steps: string[],
  appliesFrom: string, appliesUntil?: string, verifiedAt: string,
  aliases: string[], previousIds: string[]
}
type NoteText = { 'en-US': string, 'zh-Hans': string, 'zh-TW': string, 'zh-HK': string }
type Notes = Stamp & {
  versions: {
    version: string, date: string, releaseURL: string, changelogURL: string,
    sections: { title: NoteText, items: NoteText[] }[]
  }[]
}
type Download =
  | { kind: 'dmg', href: string, name: string, releaseURL: string }
  | { kind: 'releases', href: string }
```

按功能 ID 关联 `Record<string, Content>`。场景注册表使用带命名空间的入口键。前五个来自功能目录，最后一个来自功能中心，预设本身没有独立的 AppFeature。值对应路由片段和编译期已知的模块，不通过 URL 拼接任意导入路径。

```json
{
  "feature:menuBarOrganizer": "organizer",
  "feature:captions": "captions",
  "feature:switcher": "window-groups",
  "feature:notch": "island",
  "feature:mixer": "mixer",
  "hub:presets": "presets"
}
```

**校验规则**

- 拒绝未知 schema、文件间标签或 SHA 不同、重复 ID、空组引用、缺失翻译、悬空预设、重复场景映射或当前版本缺少日志。校验条目数量相对样本的变化，后续版本可增减。
- 目录以可安装条目为单位。窗口组的别名和体验锚点关联 `switcher`，不增加一个虚构的 `AppFeature`。功能搜索索引包含当前语言名称、英文名称、摘要和受控别名。
- `catalogPermissions: []` 不产生「无需任何权限」声明。例如 [菜单栏整理](MENU-BAR-ORGANIZER.md)需分别列出原生隐藏、自动排布、实时预览和浮层。系统条件按功能或子操作记录，字幕翻译的 macOS 15 要求不会覆盖整个应用的 14.0 下限。
- 生成快照时分页读取 [Tina 发布列表](https://docs.github.com/en/rest/releases/releases#list-releases)。保留已发布、非草稿、非预发布的正式版本，与标签内有日期的 `X.Y.Z` 日志条目取交集。分页不完整时停止更新。记录对应的 `html_url` 及固定提交的日志链接，历史发布页失效时回退至日志。文本按纯文本输出，保留列表结构。说明中的图片仅使用已审核的站内素材。

## 4. 页面与交互运行时

### 4.1 路由、搜索与分享

用一份页面描述表生成 `/`、`/features/`、`/playground/`、`/guide/`、`/guide/<articleId>/`、`/privacy/`、`/changelog/`。每种语言输出可直接访问的静态目录及 `index.html`。简体中文为根目录，英文为 `/en/`，其余语言采用转为小写的原生标识，如 `/pt-br/`、`/zh-hk/`。语言类型由已发布的 `AppLanguage` 生成，文中的联合类型对应 3.18.1。新增语言时覆盖清单同步更新。

- 按 [Astro 项目站部署指南](https://docs.astro.build/en/guides/deploy/github/)配置候选站点 `site=https://zbl-jerry.github.io`、`base=/tina`。所有站内链接与素材通过统一路径函数处理。英文字幕体验的预期路径为 `/tina/en/playground/#captions`。独立域名部署时只改站点配置。
- 每页生成对应语言的 `lang`、标题、描述、canonical、双向 hreflang、默认语言、分享图和 sitemap。首页的 SoftwareApplication 结构化数据取同一版本记录。锚点不单列进 sitemap。404 保留站内导航并禁止索引。
- 功能页输出完整语义化目录。脚本初始化成功后启用筛选，规范化大小写、首尾空白和 Unicode 后做子串匹配，与分组取交集。结果数通过状态区播报。访问被过滤的目标时清除冲突条件并定位，搜索词不写入 URL、磁盘或日志。
- 语言切换生成同路由链接，脚本只保留已知锚点。无脚本时回到对应语言同一页。下载区使用 `#download`，从其他页跳回同语言首页。手机提供可选中的短链接，支持时由用户主动调起系统分享。

### 4.2 桌面和窗口生命周期

首页仅渲染轻量菜单栏预览。体验页先输出六个锚点、分步图文、指南和下载入口。React 桌面就绪后接管交互。桌面包含菜单栏、Dock、窗口层、浮动面板和灵动岛。应用注册表定义各入口的标识、名称、图标、加载器和窗口策略。使用指南、设置和每个演示按各自 ID 复用窗口，多个不同窗口可以同时打开。

| 状态归属 | 内容与约束 |
| --- | --- |
| 桌面 | 外观、壁纸、视口、窗口位置与大小、层级和当前焦点。标题栏保留可抓取区域，窗口也可通过菜单排列和恢复。收窄后切换为单窗口视图，原有窗口记录保留 |
| 功能中心 | 已安装集合、启用标记和共享偏好。安装与启用独立。预设预览计算差集，确认后一次提交。移除使入口与运行态同时失效，偏好保留到重置 |
| 演示 | 共享混音器数值、音乐状态和计时器，其他控件状态按场景隔离。单项重置只影响该项。页面隐藏暂停动画和播放，计时器以目标时间重新计算 |
| 指南 | 当前文章、步骤、滚动位置、搜索结果和窗口内历史。打开新示例不卸载指南。重置桌面清空会话数据并恢复默认入口 |

```mermaid
stateDiagram-v2
    [*] --> Closed
    Closed --> Loading: 打开
    Loading --> Visible: 加载成功
    Loading --> Failed: 加载失败
    Failed --> Loading: 重试
    Visible --> Minimized: 最小化
    Minimized --> Visible: Dock 恢复
    Loading --> Closed: 取消
    Visible --> Closed: 关闭
    Minimized --> Closed: 关闭
    Failed --> Closed: 关闭
```

每个窗口单独处理加载失败和重试。按窗口 ID 与请求序号校验异步结果，丢弃已关闭或过期窗口的响应。最小化暂停窗口私有动画，保留表单和阅读位置。关闭释放局部计时器、拖拽捕获和监听。共享活动由功能状态管理，关闭设置窗口不影响灵动岛。刷新、退出或全局重置清除内存中的用户操作。

进入 `/playground/` 时打开桌面，已知场景片段只负责打开或置前目标窗口。前进、后退按路由定位，未知片段回到桌面并提示。演示深链接使用预先配置的示例状态；用户已调整的桌面中若缺少对应功能，提示确认安装或启用。不会静默覆盖用户刚设置的预设。

| 场景 | 状态与输入 | 必须保持的行为 |
| --- | --- | --- |
| 整理 | 三个有序 ID 数组、展开模式、待移动 ID。拖动和菜单共用 `move(id, zone, index)` | 同一 ID 恰好在一个区。仅在确认落点后提交，取消无副作用。展开隐藏区时保留始终隐藏区 |
| 字幕 | 预写的时间轴、当前位置、播放状态、显示模式、译文可用标记 | 用单调时钟计算句子。暂停保留位置，切模式不重启。页面隐藏时暂停，回到页面由用户继续。翻译不可用回显原文 |
| 窗口组 | 虚构窗口、保存的有序成员、当前前后层级、跳过数量 | 按示例应用标识和精确标题唯一匹配，逐项置前。跳过缺失和歧义项，不创建窗口。重置清空用户组合 |
| 灵动岛 | 展开状态、当前页、示例歌曲、计时器截止时间 | 收起时保留活动摘要，重开读取共享状态。停止功能时清理活动与刷新任务 |
| 混音器 | 以虚构应用 ID 索引音量、静音标记与静音前音量 | 设置页、面板和灵动岛通过同一动作更新，仅目标应用发生变化 |
| 预设 | 当前集合、目标集合、待确认差异、启用状态 | 样本中三个预设分别包含 8、5、3 项。应用后同步面板，取消不写入，使用指南始终可打开 |

所有可操作元素有明确名称和焦点样式。使用按钮与选择控件替代只能拖拽或悬停的操作。状态变化以文字提示，减少动态效果时跳过位移动画。示例内快捷键仅在场景获得焦点时生效，保留浏览器常用快捷键。窄屏切换成面板和列表布局。

### 4.3 使用指南的内容与呈现

内容按 `website/content/guide/<locale>/<articleId>.md` 存放。可参考[使用指南与教程样稿](WEBSITE-GUIDE.md)。每篇采用 `Guide` 元数据和 Markdown 正文，文章 ID 与步骤 ID 不随翻译或标题调整而变化。版本区间包含 `appliesFrom`，不包含可选的 `appliesUntil`；`verifiedAt` 记录实际核对过的 Tina 标签。按版本号比较，不比较字符串字典序。

| 场景 | 文章 ID | 可验证的结果 |
| --- | --- | --- |
| `organizer` | `menu-bar` | 收起后隐藏示例图标，展开后找回 |
| `captions` | `live-captions` | 同时显示两行原文与译文 |
| `window-groups` | `window-groups` | 按顺序唤起已保存的示例窗口 |
| `island` | `island` | 收起后仍显示计时活动 |
| `mixer` | `mixer` | 两个应用可独立调整音量 |
| `presets` | `presets` | 应用后功能清单与面板一致 |

构建时解析一次正文，输出完整 HTML、同源的按篇内容文件和按语言分片的本地搜索索引。渲染器只接受文章、段落、步骤、提示、图片及已登记的链接和演示动作。正文禁止任意脚本。站外可分享的规范地址指向文章，搜索结果、章节和旧别名都解析到稳定 ID。

- **静态入口** 直接打开 `/guide/live-captions/#bilingual` 时正文和步骤无需脚本。指南首页提供分类列表，脚本就绪后增加按标题、别名、症状、步骤文本搜索及类型过滤。
- **桌面入口** 桌面图标、Dock、帮助菜单与功能说明按钮均调用同一打开动作。加载目录和当前语言索引，按需请求文章。窗口内后退恢复文章与滚动位置。加载失败时保留独立文章的原生链接。
- **跟着做** 从上述步骤进入 `/playground/?guide=live-captions&step=bilingual#captions`。用注册表验证文章、步骤与场景对应关系，再并排打开指南和字幕。手机切换活动窗口时保留另一侧状态。下一步与重试由用户主动选择。分享链接仅编码公开 ID。
- **内容检查** 每个功能的 `guideId` 必须指向适用版本内的说明，六篇教程均须匹配有效场景。逐语言比对文章 ID、步骤与链接。旧 ID 生成带新地址的静态迁移页；删除时保留原因、适用版本和替代项。旧步骤不存在时定位文章开头并提示。场景缺失时保留可读教程和手动步骤。

## 5. 分发、故障与恢复

### 5.1 下载解析

生产构建按 `release.json` 的标签请求 [Release by tag](https://docs.github.com/en/rest/releases/releases#get-a-release-by-tag-name)，并在干净的临时仓库从 Tina 远端读取对应标签，用 `git rev-parse "refs/tags/$TAG^{commit}"` 解引用后与 `sourceCommit` 比对。查询失败按临时故障处理，确认已删除或指向不同提交则阻止正常部署。最新版本查询只用于发现候选升级。

只接受与 `https://github.com/zbl-jerry/tina/releases/download/vX.Y.Z/Tina-X.Y.Z.dmg` 整体匹配的初始地址，版本来自已校验的快照。拒绝带账号信息、异常查询串或其他仓库的地址。将下载结果直接写进 HTML。

| 情况 | 构建或页面行为 |
| --- | --- |
| 发布为正式版，标签与 SHA 相符，资产唯一匹配 `Tina-X.Y.Z.dmg`，状态为 `uploaded`，大小大于零 | 使用返回的 `browser_download_url`。旁边保留独立发布页及安装帮助链接 |
| 请求超时、限流、服务故障、缺包、多包同名或 URL 无效 | 每次请求设置 5 秒超时，临时网络错误最多重试一次。输出 `kind=releases`，链接 [Tina Releases](https://github.com/zbl-jerry/tina/releases)，隐藏直链和未确认的安装包信息，在构建摘要告警 |
| 标签被移动、版本不一致、对应发布被撤回或转为预发布 | 阻止该快照上线，通知维护者。若线上版本受影响，启动仅保留发布页链接的应急部署 |
| 发布后资产被移除或访问 GitHub 失败 | 浏览器原生链接无法判断下载是否成功。页面常驻备用入口，下一轮检查告警，必要时切换应急模式 |

网站不代理文件，不把点击当作下载成功。安装说明按版本维护，3.18.1 的签名与公证提示参照[该版本说明](https://github.com/zbl-jerry/tina/releases/tag/v3.18.1)及[仓库排障指南](TROUBLESHOOTING.md#the-app-will-not-open)。

<a id="maintenance"></a>

### 5.2 维护流程与责任

**应用升级** 使用产品的正式标签作为更新依据。**网站独立修改** 使用网站提交作为更新依据。生产页面和构建摘要均显示对应的 Tina 版本，构建清单另存网站 SHA、产品 SHA、文章索引版本与下载模式。这样可单独判断是应用数据滞后、文章有误，还是演示代码出错。

1. **记录影响。** 应用 PR 说明涉及的功能 ID、设置路径、权限、行为变化和复现条件。候选文案放入更新分支，或保存为不参与生产渲染的待发布稿。发布前不把新行为混入公开页面。
2. **发现新版本。** [正式发布事件](https://docs.github.com/en/actions/reference/workflows-and-actions/events-that-trigger-workflows#release)触发只读准备任务，显式过滤预发布。读取 `dev` 上的站点工具，产品数据固定到已核对的标签。每天对账一次，并允许维护者手动指定标签补跑。事件来自标签时不直接部署 Pages。
3. **生成差异。** 同时比较目录、权限、预设、语言、版本日志和应用 PR 的影响说明。按 `featureId → guideId / scene / 素材` 反查关联项。无法自动匹配的日志逐项进入待核对列表。没有新增 ID 的补丁版本也走此流程。
4. **交付候选。** 以仓库、标签、产品 SHA 识别同一候选。重跑更新报告，复用同一升级分支，标签同名但 SHA 不同则中止。准备任务输出快照、版本记录草稿和差异清单，维护者在官网升级 PR 内确认文案、补齐教程和必要的代码。未处理的变化阻止该次快照升级。
5. **审阅与上线。** 内容维护者核对每项变化、适用版本与翻译，网站维护者校验预览和回归，发布维护者核对资产。合并后重新校验当前产品版本与候选顺序，防止过时的升级覆盖新版本。检查各语言关键页面、文章链接及下载入口，失败时执行回滚。

| 变更类型 | 维护者修改什么 | 如何验证 |
| --- | --- | --- |
| 新功能、改名或权限调整 | 更新快照并检查 `content/` 中的摘要、入口、指南、权限、别名、截图。需要交互时添加注册项、状态转换与跟做步骤 | 搜索新旧名称，核对条件与拒绝权限时的结果，检查原链接和当前版本 |
| 应用 Bug 修复 | 更新快照和日志。影响可见行为时调整演示、教程和排障版本范围；纯内部改动写明判断依据 | 用原始复现步骤验证。只有性能变化时不虚构网页中的性能指标 |
| 官网自身 Bug | 在 `src/` 或站点脚本中补回归用例并修复。保留三个产品快照文件 | 测试原故障和相邻路径，核对产品版本、下载地址和指南适用范围没有漂移 |
| 说明或教程修订 | 修改对应文章与翻译，保留稳定步骤 ID，重新生成网页、桌面内容及搜索索引 | 在静态页面和指南窗口打开相同步骤，检索修订后的文字，验证旧地址 |
| 工具链或依赖升级 | 单独更新站点锁文件及必要配置，保留同一产品样本 | 比较产物、路径、体积、浏览器交互及旧快照兼容性，避免改变原生构建 |

**示例** [3.18.1 的变更](https://github.com/zbl-jerry/tina/releases/tag/v3.18.1)包括混音器 CPU 占用降低和静音期间音量键调节修复。前者更新日志即可。后者要核对混音器说明和示例是否涉及音量键；若网页只提供滑块，记录键盘行为不适用，避免给访客承诺演示未提供的能力。

**升级记录** `content/changes/<tag>.json` 逐条记录变更来源、关联功能、受影响文章与场景、处理结论、无需改动的理由及验证记录。以 `3.18.1` 为例，下面展示其中一条记录的填写方式。

```json
{
  "tag": "v3.18.1",
  "change": "混音器播放时降低 CPU 占用",
  "featureIds": ["mixer"],
  "review": ["guide/mixer", "scene/mixer"],
  "decision": "notes-only",
  "reason": "本次性能调整不改变操作步骤，网页示例不展示真实 CPU 占用"
}
```

### 5.3 构建与部署

| 触发方式 | 执行内容 | 部署权限 |
| --- | --- | --- |
| PR | 离线样本校验、类型检查、测试、静态构建、站内链接和可访问性检查。快照变化时在 macOS 重导对比 | 只读，禁止发布和访问部署凭据 |
| `dev` 合入网站相关变更 | 固定网站提交，在线校验对应 Release，执行生产构建与检查，上传静态产物 | 独立部署任务只接受受保护的 `dev` |
| 正式发布、每日检查或手动准备 | 检查稳定版是否变化、已部署资产是否有效。新版本生成差异报告和候选快照供审阅 | 不自动修改源码或发布应用 |
| `dev` 手动重建 | 修复临时降级、回滚或切换仅发布页模式 | 与正式部署使用相同环境和检查 |

使用 [GitHub Pages 自定义工作流](https://docs.github.com/en/pages/getting-started-with-github-pages/using-custom-workflows-with-github-pages)。构建为 `contents: read`，只上传 `website/dist/`。部署任务绑定 `github-pages` 环境，授予 `pages: write` 和 `id-token: write`，不运行导出器或 PR 代码。部署串行，丢弃已被新提交替代的候选。应用发布仍由维护者执行，既有 [CI](../.github/workflows/ci.yml) 不承担网站发布。

**回滚** 每次记录网页提交、产品标签、产品 SHA、下载模式和产物校验值。部署后检查各语言首页、指南文章、深链接、样式与下载目标。异常时在 `dev` 恢复上一次通过的官网代码和快照并重建。若产品版本已撤回，优先从安全快照构建仅含发布列表链接的页面，禁用旧 DMG。恢复后复核所有语言和文章索引，原生应用发行记录保持不变。

## 6. 性能、隐私与运行维护

| 项目 | 目标与验证方法 |
| --- | --- |
| 首屏预算 | 每种语言首页初始 JS ≤ 50 KiB gzip，首屏图片合计 ≤ 500 KiB。固定图片长宽，首屏主图优先，其余延迟加载。首页网络记录中无 React 和完整场景资源 |
| 体验页预算 | 首个场景含框架的 JS ≤ 150 KiB gzip，其他场景仅在选中后请求。场景切换 20 次后后台无残留定时器或重复监听 |
| 指南与缓存 | 目录、文章和搜索索引使用同一构建清单，内容文件名包含摘要。打开旧标签页遇到过期资源，提示刷新并保留文章原地址，绝不混用不同版本的教程和演示 |
| 渲染性能 | 对生产构建的各语言首页分别用固定版本的 Lighthouse 移动预设、冷缓存运行 3 次，分别取中位数。LCP ≤ 2.5 秒，CLS ≤ 0.1。记录工具版本和报告，作为实验室基线 |
| 隐私 | 站内图标、图片、脚本与样例同源。禁用第三方追踪和远程字体。加载和演示阶段不向 GitHub API 发送客户端请求。外部跳转只在用户明确操作时发生 |
| 内容与安全 | 转义外部文本，拒绝未审阅 HTML、任意脚本地址和非预期下载地址。稿件中不含访问令牌、真实标题或个人截图。素材清单记录来源、许可核对及对应 Tina 版本 |
| 可观测性 | CI 摘要报告版本差异、缺失翻译、链接异常、下载降级和体积变化。保留构建日志与测试报告。用户体验目标通过 PRD 的任务测试评估 |

<a id="verification"></a>

## 7. 统一发布验证矩阵

下面是网站实现后的验收计划。每项记录网站提交、快照标签、语言、测试环境、实际结果以及失败时的截图或日志。

| 需求 | 验证方式 | 必须覆盖 |
| --- | --- | --- |
| WEB-01、WEB-11 | 生产构建、截图、网络与性能检查 | 320、390、768、1440 像素宽，200% 缩放，禁用脚本，减少动态效果，首屏预算 |
| WEB-02 | 数据契约、搜索单测与浏览器测试 | 3.18.1 的 98 项、8 组、3 预设，别名、空结果、锚点和过滤冲突，重复或缺失 ID 构建失败 |
| WEB-03 | 浏览器端到端测试 | 冷启动、窗口置前与缩放、Dock 恢复、外观、面板联动、重置、加载失败与重试、迟到响应、手机切换 |
| WEB-04 | 状态单测与键盘、触摸测试 | 跨区移动、取消、始终隐藏、显示全部、重置，无重复 ID |
| WEB-05 | 模拟时钟和权限请求监测 | 暂停、换模式、缺译文、页面隐藏、重播，无音频采集请求 |
| WEB-06 | 合成窗口样本 | 有序唤起，缺失、重名和全部不可用，重置后状态正确 |
| WEB-07、WEB-08 | 固定 API 响应、日志快照和发布后冒烟检查 | 正常 DMG、超时、限流、错误仓库、错版、标签移动、撤回、历史链接、仅发布页模式和回滚。验证有日期的 `3.8.1-beta.1` 仍被排除 |
| WEB-09、WEB-10 | 网络拦截、存储检查、多语言路由遍历 | 被动外部请求与敏感 API 调用为零，样本 15 种语言切换保留合法锚点，根路径与 `/tina/` 两种构建均通过 |
| WEB-12、WEB-13 | 状态与多窗口集成测试 | 灵动岛收放、计时器恢复、应用独立音量、静音还原、面板和设置同步，无真实系统操作 |
| WEB-14 | 预设快照与交互测试 | 三种预设的差集、预览取消、卸载停止、偏好恢复、指南始终可达 |
| WEB-15、WEB-16 | 遍历文章链接和六个教程 | 98 项功能说明覆盖、各语言步骤一致、搜索与空态、旧链接、无脚本阅读、Dock 打开、并排跟做和手机返回 |
| WEB-17、WEB-18 | 用固定发布样本演练维护流程 | 新增项、无 ID 变化的补丁、漏发和重复事件、过时候选、网页修复、文章改名、过期缓存、失败回滚 |

浏览器测试使用 Chromium、WebKit 和 Firefox，发布前用 macOS Safari 和 iPhone Safari 复查触摸布局、焦点及分享。原生数据导出器若涉及 Swift 构建脚本改动，额外按照[工程验证指南](DEVELOPMENT.md#choose-verification)验证原有构建、自测和相关行为套件。

**统一交付** 同一候选构建需通过完整矩阵、用户试用与回滚演练。发布时同步更新网页、桌面、六个场景、各语言指南和索引。后续单独修复网站时保留全量构建与链接检查，同时按受影响范围执行交互回归。
