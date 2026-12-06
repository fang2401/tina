---
name: tina-feature-research
description: 调研开源 App 是否值得在 Tina 中实现，按 feature issue 模板输出证据和决策。
---

用 README、发布记录和 issue 了解用户任务、现有替代方案和痛点。用静态探测脚本 `scripts/probe_macos_project.sh` 检查上游项目，并通过 `FeatureCatalog.swift`、服务和已有 issue 核查重复。记录可核实的版本、日期和证据。

目标功能须支持 macOS 15 和原生实现，对 macOS 14 说明降级或隐藏方式。无上游 release 时跳过包体评估。有 release 时记录实际产物大小。≤30 MB 是正面信号，超过时默认延期，能证明目标功能可独立剥离时可以考虑 MVP。另算 Tina 的增量体积。评估权限、私有 API、维护成本以及用户新增能力。

按 `references/report-template.md` 输出 pursue、MVP、defer 或 reject，标明证据、未知项和范围。仅在用户明确要求时提交 issue。调研用文本证据，避免启动目标 App 或截图。
