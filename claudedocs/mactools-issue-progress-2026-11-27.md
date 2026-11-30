# MacTools issue 开发进度（2026-11-27）

分支均基于 `dev@c14d1ee`，每个 issue 一个 worktree。验收：本地 `./build.sh --test` 通过 → PR 到 `dev` → CI 绿 → 合并 → 关闭 issue。

| Issue | 分支 / worktree | 状态 | 备注 |
|---|---|---|---|
| #27 中央快捷键注册状态 | 已合并 | ✅ 完成 | PR #41 合并（af5e5bf），issue 已关闭 | 新增 `ShortcutRegistrationAudit`；QuickToolHotkey + 5 个服务上报；中央页横幅/行提示/重试；macOS 冲突检测 |
| #37 Cleaner Xcode Archives/SwiftPM | 已合并 | ✅ 完成 | PR #42 合并（94d4ebf），issue 已关闭 |
| #31 菜单栏 Wi-Fi/音量 | 已合并 | ✅ 完成 | PR #47 合并（299ea15），issue 已关闭 | 复用 MenuBarMetric；公开 API；15 语言 |
| #26 自动化规则 | 已合并 | ✅ 完成 | PR #52 → 0007ef3 | 4 类触发 → 单个功能开关；无链式/破坏性动作 |
| #28 Cleaner 运行历史 | 已合并 | ✅ 完成 | PR #43 → bdeb63a | 逐条记录 + 废纸篓去向 + 最近 20 次只读历史 |
| #29 Quick Toggles 系统开关 | `feature/quick-toggle-switches` / `tina-worktrees/issue-29` | PR #44，CI 中 | 4 个开关；True Tone/Siri 不做 |
| #30 动作网格 | 未实现 | 已按 defer 关闭 | 与 Radial Menu/Quick panel/Command Bar 重复 |
| #32 输入重映射 | 已合并 | ✅ 完成 | PR #50 → 245cbf0 | 单键映射；CGEventTap；无权限不吞键 |
| #33 启动项管理器 | 已合并 | ✅ 完成 | PR #46 → dd6db3c | 新 AppFeature `.launchItems`；用户域可停/启，系统域只读，不删除 |
| #34 Finder 右键扩展 | 未实现 | 已按 defer 关闭 | 需要新 Finder Sync extension target |
| #35 Cleaner 系统数据汇总 | 已合并 | ✅ 完成 | PR #45 合并（b07935c），issue 已关闭 |
| #36 触控板手势 | 未实现 | 已按 defer 关闭 | MultitouchSupport 私有框架 |
| #38 App 修复 | 已合并 | ✅ 完成 | PR #51 → 9773591 | 新 AppFeature `.appRepair`；仅签名有效时移除隔离 |
| #39 macOS 设置快照 | 已合并 | ✅ 完成 | PR #49 → f026ac8 | 10 个白名单键、应用前备份可回滚 |
| #40 使用统计 | 已合并 | ✅ 完成 | PR #48 → 9cdb7ff | 仅计数与时长；本地 JSON；7/30/90 天 |

## 流程约定

- 每个 issue 独立 worktree，分支 `feature/<slug>`，PR 目标 `dev`。
- PR 模板要求用 `Refs #N`，不要 `Closes`；合并后由我手动关闭 issue。
- 提交信息带 `Co-Authored-By: Claude Opus 5 <noreply@anthropic.com>`。
- 本地完整测试通过才推送；CI 最新 run 绿才合并。
