export type ControlSpec =
  | {
      type: 'toggle'
      key: string
      labelZh: string
      labelEn: string
      descZh?: string
      descEn?: string
      defaultVal: boolean
    }
  | {
      type: 'select'
      key: string
      labelZh: string
      labelEn: string
      options: { value: string; zh: string; en: string }[]
      defaultVal: string
    }
  | {
      type: 'segment'
      key: string
      labelZh: string
      labelEn: string
      options: { value: string; zh: string; en: string }[]
      defaultVal: string
    }
  | {
      type: 'slider'
      key: string
      labelZh: string
      labelEn: string
      min: number
      max: number
      step: number
      unit: string
      defaultVal: number
    }
  | {
      type: 'shortcut'
      key: string
      labelZh: string
      labelEn: string
      defaultVal: string
    }
  | {
      type: 'action'
      key: string
      labelZh: string
      labelEn: string
      hudZh: string
      hudEn: string
    }

export interface FeatureSectionSpec {
  titleZh: string
  titleEn: string
  controls: ControlSpec[]
}

export interface FeatureSchema {
  pageTitleZh?: string
  pageTitleEn?: string
  subtitleZh?: string
  subtitleEn?: string
  sections: FeatureSectionSpec[]
  noteZh?: string
  noteEn?: string
}

/**
 * 1:1 schema mirror of real Tina Settings views (audited against live Tina.app
 * accessibility trees, screenshots, and Sources/Tina/UI/Settings/*.swift).
 */
export const FEATURE_SCHEMAS: Record<string, FeatureSchema> = {
  // ── 实用工具 (Utilities) ──────────────────────────────────────────────
  commandBar: {
    subtitleZh: '一个快捷键就能在当前屏幕上打开输入框。输入几个字母，按下 Return 即可完成。输入的内容不会保存。',
    subtitleEn: 'Open a search bar anywhere with one shortcut. Type a few letters and press Return.',
    sections: [
      {
        titleZh: '命令栏',
        titleEn: 'Command Bar',
        controls: [
          { type: 'action', key: 'openNow', labelZh: '立即打开命令栏', labelEn: 'Open Command Bar Now', hudZh: '已打开命令栏 (⌥Space)', hudEn: 'Opened Command Bar (⌥Space)' },
          { type: 'toggle', key: 'compact', labelZh: '紧凑模式', labelEn: 'Compact mode', descZh: '命令栏打开时不显示建议，输入时才显示结果。', descEn: 'Hide suggestions until you start typing.', defaultVal: false },
          {
            type: 'segment',
            key: 'skinTone',
            labelZh: '肤色',
            labelEn: 'Skin tone',
            options: [
              { value: '0', zh: '✋', en: '✋' },
              { value: '1', zh: '✋🏻', en: '✋🏻' },
              { value: '2', zh: '✋🏼', en: '✋🏼' },
              { value: '3', zh: '✋🏽', en: '✋🏽' },
              { value: '4', zh: '✋🏾', en: '✋🏾' },
              { value: '5', zh: '✋🏿', en: '✋🏿' },
            ],
            defaultVal: '0',
          },
          {
            type: 'segment',
            key: 'gridSize',
            labelZh: '网格大小',
            labelEn: 'Grid size',
            options: [
              { value: 'small', zh: '小', en: 'Small' },
              { value: 'medium', zh: '中', en: 'Medium' },
              { value: 'large', zh: '大', en: 'Large' },
            ],
            defaultVal: 'medium',
          },
        ],
      },
      {
        titleZh: '快捷键',
        titleEn: 'Shortcuts',
        controls: [
          { type: 'toggle', key: 'globalHotkey', labelZh: '打开命令栏的全局快捷键', labelEn: 'Global shortcut to open Command Bar', defaultVal: true },
          { type: 'shortcut', key: 'hotkey', labelZh: '快捷键', labelEn: 'Shortcut', defaultVal: '⌥Space' },
          { type: 'toggle', key: 'emojiHotkey', labelZh: '表情网格的全局快捷键', labelEn: 'Global shortcut for Emoji Grid', defaultVal: false },
          { type: 'toggle', key: 'menuCommands', labelZh: '菜单命令', labelEn: 'Menu commands', defaultVal: false },
          { type: 'shortcut', key: 'menuKey', labelZh: '菜单命令快捷键', labelEn: 'Menu command shortcut', defaultVal: '⌃⌥⇧⌘/' },
        ],
      },
    ],
    noteZh: '试试：100 km to mi · 2+2*3 · brightness 40 · fire · battery',
    noteEn: 'Try: 100 km to mi · 2+2*3 · brightness 40 · fire · battery',
  },

  macSettings: {
    subtitleZh: '只读写用户级设置。不需要管理员权限，不涉及隐私权限，不修改系统级内容。',
    subtitleEn: 'Reads and writes user-level defaults only. No admin or privacy permissions required.',
    sections: [
      {
        titleZh: '快照操作',
        titleEn: 'Snapshot Actions',
        controls: [
          { type: 'action', key: 'save', labelZh: '保存快照', labelEn: 'Save Snapshot', hudZh: '已保存当前 macOS 用户设置快照', hudEn: 'Saved current macOS settings snapshot' },
        ],
      },
    ],
  },

  launchItems: {
    subtitleZh: '这些代理和守护进程在后台启动，不显示窗口。这里只能停止你自己的用户代理，不会删除任何内容。',
    subtitleEn: 'Background launch agents and daemons. You can stop your own user agents without deleting anything.',
    sections: [
      {
        titleZh: '你的代理',
        titleEn: 'Your Agents',
        controls: [
          { type: 'toggle', key: 'agent1', labelZh: 'com.tina.helper.login', labelEn: 'com.tina.helper.login', descZh: '运行中 · ~/Library/LaunchAgents', descEn: 'Running · ~/Library/LaunchAgents', defaultVal: true },
          { type: 'toggle', key: 'agent2', labelZh: 'com.homebrew.autoupdate', labelEn: 'com.homebrew.autoupdate', descZh: '已加载，未运行', descEn: 'Loaded, not running', defaultVal: true },
          { type: 'toggle', key: 'agent3', labelZh: 'com.google.keystone.agent', labelEn: 'com.google.keystone.agent', descZh: '未加载', descEn: 'Not loaded', defaultVal: false },
        ],
      },
    ],
  },

  inputRemapping: {
    subtitleZh: '只支持单键到单键/快捷键的映射。宏、录制序列和滚轮重映射不在本工具范围内。',
    subtitleEn: 'Single-key to single-key or shortcut remapping only. Macros and scroll remapping are out of scope.',
    sections: [
      {
        titleZh: '输入重映射',
        titleEn: 'Input Remapping',
        controls: [
          { type: 'toggle', key: 'enabled', labelZh: '输入重映射', labelEn: 'Input remapping', defaultVal: false },
          { type: 'action', key: 'addRule', labelZh: '添加规则', labelEn: 'Add Rule', hudZh: '已添加映射规则：Caps Lock → Escape', hudEn: 'Added remap rule: Caps Lock → Escape' },
        ],
      },
    ],
  },

  usageStats: {
    subtitleZh: '本机只保存次数与时长：不记录键码、输入内容、窗口标题或路径。',
    subtitleEn: 'Only counts and durations are stored locally: no keycodes, text, window titles, or paths.',
    sections: [
      {
        titleZh: '使用统计',
        titleEn: 'Usage Stats',
        controls: [
          { type: 'toggle', key: 'enabled', labelZh: '使用统计', labelEn: 'Usage stats', defaultVal: true },
          {
            type: 'select',
            key: 'retention',
            labelZh: '保留',
            labelEn: 'Keep for',
            options: [
              { value: '7', zh: '7 天', en: '7 days' },
              { value: '30', zh: '30 天', en: '30 days' },
              { value: '90', zh: '90 天', en: '90 days' },
              { value: '365', zh: '1 年', en: '1 year' },
            ],
            defaultVal: '30',
          },
          { type: 'action', key: 'clear', labelZh: '清除统计', labelEn: 'Clear Stats', hudZh: '已清除本地统计记录', hudEn: 'Cleared local usage statistics' },
        ],
      },
    ],
    noteZh: '所有数据只留在这台 Mac。',
    noteEn: 'All data stays on this Mac.',
  },

  appRepair: {
    subtitleZh: '只列出带隔离属性、签名无效或被 Gatekeeper 拒绝的 App。仅当签名有效时才提供移除隔离。',
    subtitleEn: 'Lists apps with quarantine attributes, invalid signatures, or Gatekeeper blocks.',
    sections: [
      {
        titleZh: 'App 修复',
        titleEn: 'App Repair',
        controls: [
          { type: 'action', key: 'scan', labelZh: '重新扫描 /Applications', labelEn: 'Rescan /Applications', hudZh: '扫描完成：未发现受损或被隔离的 App', hudEn: 'Scan complete: no quarantined or damaged apps found' },
        ],
      },
    ],
  },

  automation: {
    subtitleZh: '一个触发，一个动作。不做链式、延时或破坏性操作。',
    subtitleEn: 'One trigger, one action. No chaining, delays, or destructive operations.',
    sections: [
      {
        titleZh: '自动化',
        titleEn: 'Automation',
        controls: [
          { type: 'toggle', key: 'enabled', labelZh: '自动化', labelEn: 'Automation', defaultVal: false },
          { type: 'action', key: 'addRule', labelZh: '添加规则', labelEn: 'Add Rule', hudZh: '已添加规则：插入电源 → 开启保持唤醒', hudEn: 'Added rule: Power connected → Keep Awake' },
        ],
      },
    ],
  },

  quickLauncher: {
    subtitleZh: '一个汇集你最爱工具的悬浮面板，随时随地用快捷键唤出。',
    subtitleEn: 'A floating launcher for your favorite tools, summoned from anywhere.',
    sections: [
      {
        titleZh: '快捷面板',
        titleEn: 'Quick Panel',
        controls: [
          { type: 'action', key: 'open', labelZh: '打开快捷面板', labelEn: 'Open Quick Panel', hudZh: '已唤出快捷面板 (⌃⌘V)', hudEn: 'Opened Quick Panel (⌃⌘V)' },
          { type: 'toggle', key: 'global', labelZh: '全局快捷键', labelEn: 'Global shortcut', defaultVal: true },
          { type: 'shortcut', key: 'hotkey', labelZh: '快捷键', labelEn: 'Shortcut', defaultVal: '⌃⌘V' },
        ],
      },
    ],
    noteZh: '使用调整按钮来选择、隐藏和拖动工具。',
    noteEn: 'Use the customize button to pick, hide, and reorder tools.',
  },

  quickToggles: {
    subtitleZh: '在菜单栏面板和快捷面板中一键执行的系统操作。',
    subtitleEn: 'One-click system actions in the menu bar panel and quick launcher.',
    sections: [
      {
        titleZh: '快捷操作',
        titleEn: 'Quick Toggles',
        controls: [
          { type: 'action', key: 'darkMode', labelZh: '切换到深色模式', labelEn: 'Switch to Dark Mode', hudZh: '已切换外观模式', hudEn: 'Toggled Dark Mode' },
          { type: 'toggle', key: 'kbLight', labelZh: '键盘背光', labelEn: 'Keyboard backlight', defaultVal: false },
          { type: 'slider', key: 'kbLevel', labelZh: '背光亮度', labelEn: 'Backlight level', min: 0, max: 100, step: 5, unit: '%', defaultVal: 0 },
        ],
      },
    ],
  },

  quitApps: {
    subtitleZh: '列出打开的应用，可逐个退出、全部退出，或退出最前面应用以外的所有应用。退出任何应用前都会先显示列表。',
    subtitleEn: 'List open apps to quit individually, quit all, or quit everything except the frontmost app.',
    sections: [
      {
        titleZh: '退出应用',
        titleEn: 'Quit Apps',
        controls: [
          { type: 'action', key: 'quitAll', labelZh: '退出所有应用', labelEn: 'Quit All Apps', hudZh: '已预览可退出应用列表', hudEn: 'Previewed running apps to quit' },
          { type: 'toggle', key: 'allHotkeyOn', labelZh: '全局快捷键: 退出所有应用', labelEn: 'Global shortcut: Quit all apps', defaultVal: false },
          { type: 'shortcut', key: 'allHotkey', labelZh: '快捷键', labelEn: 'Shortcut', defaultVal: '⌃⌥⌘Q' },
          { type: 'toggle', key: 'othersHotkeyOn', labelZh: '全局快捷键: 退出最前面应用以外的所有应用', labelEn: 'Global shortcut: Quit all except frontmost', defaultVal: false },
          { type: 'shortcut', key: 'othersHotkey', labelZh: '快捷键', labelEn: 'Shortcut', defaultVal: '⌃⌥⌘O' },
        ],
      },
    ],
  },

  cameraPreview: {
    subtitleZh: '通话前看看自己的状态。',
    subtitleEn: 'Check how you look before joining a call.',
    sections: [
      {
        titleZh: '相机预览',
        titleEn: 'Camera Preview',
        controls: [
          { type: 'action', key: 'open', labelZh: '打开预览', labelEn: 'Open Preview', hudZh: '已打开本地相机预览窗口', hudEn: 'Opened local camera preview' },
          { type: 'toggle', key: 'global', labelZh: '全局快捷键', labelEn: 'Global shortcut', defaultVal: false },
          { type: 'shortcut', key: 'hotkey', labelZh: '快捷键', labelEn: 'Shortcut', defaultVal: '⌃⌥⌘W' },
        ],
      },
    ],
  },

  wallpaper: {
    subtitleZh: '无需打开系统设置即可选择静态壁纸。',
    subtitleEn: 'Pick static wallpapers without opening System Settings.',
    sections: [
      {
        titleZh: '壁纸',
        titleEn: 'Wallpaper',
        controls: [
          { type: 'toggle', key: 'allSpaces', labelZh: '在所有空间显示', labelEn: 'Show on all Spaces', defaultVal: false },
          { type: 'action', key: 'openSettings', labelZh: '打开壁纸设置', labelEn: 'Open Wallpaper Settings', hudZh: '已打开壁纸选择器', hudEn: 'Opened wallpaper picker' },
        ],
      },
    ],
  },

  scratchpad: {
    subtitleZh: '在独立标签页中自动保存的速记。',
    subtitleEn: 'Auto-saved quick notes in independent tabs.',
    sections: [
      {
        titleZh: '草稿板',
        titleEn: 'Scratchpad',
        controls: [
          { type: 'action', key: 'open', labelZh: '打开草稿板', labelEn: 'Open Scratchpad', hudZh: '已打开悬浮草稿板 (⌃⌥⌘N)', hudEn: 'Opened Scratchpad (⌃⌥⌘N)' },
          {
            type: 'select',
            key: 'autoClear',
            labelZh: '自动清空',
            labelEn: 'Auto clear',
            options: [
              { value: 'never', zh: '从不', en: 'Never' },
              { value: '1h', zh: '1 小时后', en: 'After 1 hour' },
              { value: '24h', zh: '24 小时后', en: 'After 24 hours' },
              { value: '7d', zh: '7 天后', en: 'After 7 days' },
            ],
            defaultVal: 'never',
          },
          { type: 'toggle', key: 'closeOutside', labelZh: '点击外部时关闭', labelEn: 'Close when clicking outside', defaultVal: false },
          { type: 'slider', key: 'fontSize', labelZh: '文字大小', labelEn: 'Text size', min: 11, max: 22, step: 1, unit: 'pt', defaultVal: 13 },
          { type: 'slider', key: 'bgOpacity', labelZh: '草稿板背景', labelEn: 'Background opacity', min: 20, max: 100, step: 5, unit: '%', defaultVal: 25 },
          { type: 'toggle', key: 'global', labelZh: '全局快捷键', labelEn: 'Global shortcut', defaultVal: false },
          { type: 'shortcut', key: 'hotkey', labelZh: '快捷键', labelEn: 'Shortcut', defaultVal: '⌃⌥⌘N' },
        ],
      },
    ],
  },

  cleaningMode: {
    subtitleZh: '锁定键盘，便于安全清洁。',
    subtitleEn: 'Lock your keyboard to wipe it safely.',
    sections: [
      {
        titleZh: '清洁模式',
        titleEn: 'Cleaning Mode',
        controls: [
          { type: 'action', key: 'lockNow', labelZh: '立即锁定键盘', labelEn: 'Lock Keyboard Now', hudZh: '已进入清洁模式（按住 ⌘Q 退出）', hudEn: 'Entered Cleaning Mode' },
          { type: 'toggle', key: 'keepVisible', labelZh: '保持屏幕可见', labelEn: 'Keep screen visible', descZh: '在屏幕角落显示小巧的指示条，而不调暗屏幕内容。', descEn: 'Show a compact corner indicator instead of dimming the screen.', defaultVal: false },
        ],
      },
    ],
  },

  screenshot: {
    pageTitleZh: '截屏',
    pageTitleEn: 'Screenshot',
    subtitleZh: '截取区域、窗口或整个屏幕。',
    subtitleEn: 'Capture an area, a window, or the entire screen.',
    sections: [
      {
        titleZh: '屏幕捕捉',
        titleEn: 'Screen Capture',
        controls: [
          { type: 'toggle', key: 'enabled', labelZh: '截屏', labelEn: 'Screenshot', defaultVal: true },
          { type: 'toggle', key: 'recent', labelZh: '最近捕捉', labelEn: 'Recent captures', defaultVal: false },
        ],
      },
      {
        titleZh: '截屏',
        titleEn: 'Screenshot',
        controls: [
          { type: 'action', key: 'captureNow', labelZh: '立即截取', labelEn: 'Capture Now', hudZh: '已启动区域/窗口截屏', hudEn: 'Started area/window capture' },
          { type: 'toggle', key: 'fullScreenOn', labelZh: '捕捉整个屏幕', labelEn: 'Capture full screen', defaultVal: false },
          { type: 'shortcut', key: 'fullScreenKey', labelZh: '快捷键', labelEn: 'Shortcut', defaultVal: '⌃⌥⌘3' },
          { type: 'toggle', key: 'editLatestOn', labelZh: '编辑最新截屏', labelEn: 'Edit latest screenshot', defaultVal: false },
          { type: 'shortcut', key: 'editLatestKey', labelZh: '快捷键', labelEn: 'Shortcut', defaultVal: '⌃⌥⌘E' },
          { type: 'toggle', key: 'editCopiedOn', labelZh: '编辑已拷贝的图像', labelEn: 'Edit copied image', defaultVal: false },
          { type: 'shortcut', key: 'editCopiedKey', labelZh: '快捷键', labelEn: 'Shortcut', defaultVal: '⌃⌥⌘P' },
          {
            type: 'select',
            key: 'afterCapture',
            labelZh: '贴图 · 白板',
            labelEn: 'Pin · Board',
            options: [
              { value: 'pin', zh: '贴图 · 白板', en: 'Pin · Whiteboard' },
              { value: 'copy', zh: '仅拷贝到剪贴板', en: 'Copy to clipboard' },
              { value: 'save', zh: '直接存储到桌面', en: 'Save to Desktop' },
            ],
            defaultVal: 'pin',
          },
          { type: 'toggle', key: 'freeze', labelZh: '选择时冻结屏幕', labelEn: 'Freeze screen while selecting', descZh: '拖动可截取定格画面中的区域，点按可截取该时刻的窗口。', descEn: 'Drag to capture a frozen region or click a window.', defaultVal: false },
          { type: 'toggle', key: 'hideTina', labelZh: '隐藏 Tina 窗口', labelEn: 'Hide Tina windows', defaultVal: true },
          {
            type: 'segment',
            key: 'delay',
            labelZh: '延迟',
            labelEn: 'Delay',
            options: [
              { value: '0', zh: '关闭', en: 'Off' },
              { value: '3', zh: '3 秒', en: '3s' },
              { value: '5', zh: '5 秒', en: '5s' },
              { value: '10', zh: '10 秒', en: '10s' },
            ],
            defaultVal: '0',
          },
        ],
      },
    ],
  },

  screenshotScrolling: {
    pageTitleZh: '滚动截图',
    pageTitleEn: 'Scrolling Capture',
    subtitleZh: '选择区域后使用鼠标或触控板滚动，再按下回车键或“完成”进行拼接。',
    subtitleEn: 'Select a region, scroll with mouse or trackpad, then press Return to stitch.',
    sections: [
      {
        titleZh: '滚动截图',
        titleEn: 'Scrolling Capture',
        controls: [
          { type: 'toggle', key: 'enabled', labelZh: '滚动截图', labelEn: 'Scrolling capture', defaultVal: true },
          { type: 'action', key: 'start', labelZh: '滚动截图', labelEn: 'Start Scrolling Capture', hudZh: '已启动滚动截图拼接', hudEn: 'Started scrolling capture' },
          { type: 'toggle', key: 'autoScroll', labelZh: '自动滚动', labelEn: 'Auto scroll', descZh: '滚动所选区域，没有新内容时停止。需要辅助功能权限。', descEn: 'Automatically scroll the region until no new content appears.', defaultVal: false },
          { type: 'toggle', key: 'hideTina', labelZh: '隐藏 Tina 窗口', labelEn: 'Hide Tina windows', defaultVal: true },
          {
            type: 'segment',
            key: 'delay',
            labelZh: '延迟',
            labelEn: 'Delay',
            options: [
              { value: '0', zh: '关闭', en: 'Off' },
              { value: '3', zh: '3 秒', en: '3s' },
              { value: '5', zh: '5 秒', en: '5s' },
              { value: '10', zh: '10 秒', en: '10s' },
            ],
            defaultVal: '0',
          },
        ],
      },
    ],
  },

  screenRecorder: {
    subtitleZh: '录制一块区域、某个窗口或整个屏幕。',
    subtitleEn: 'Record an area, a window, or the entire screen.',
    sections: [
      {
        titleZh: '屏幕录制',
        titleEn: 'Screen Recorder',
        controls: [
          { type: 'action', key: 'start', labelZh: '开始录制', labelEn: 'Start Recording', hudZh: '已准备屏幕录制选区', hudEn: 'Ready to record screen' },
          {
            type: 'segment',
            key: 'countdown',
            labelZh: '倒计时',
            labelEn: 'Countdown',
            options: [
              { value: '0', zh: '关闭', en: 'Off' },
              { value: '3', zh: '3 秒', en: '3s' },
              { value: '5', zh: '5 秒', en: '5s' },
              { value: '10', zh: '10 秒', en: '10s' },
            ],
            defaultVal: '0',
          },
          { type: 'toggle', key: 'sysAudio', labelZh: '录制 Mac 的声音', labelEn: 'Record Mac audio', descZh: '你听到的声音都会一起录进去，单独放在一条音轨上，之后可以把它静音。', descEn: 'Captured on a separate audio track so you can mute it later.', defaultVal: true },
          { type: 'toggle', key: 'micAudio', labelZh: '录制麦克风', labelEn: 'Record microphone', descZh: '你的声音会进入独立音轨，并可在编辑器中调整。', descEn: 'Recorded to its own track for editing.', defaultVal: false },
          { type: 'toggle', key: 'pip', labelZh: '摄像头画中画', labelEn: 'Camera picture-in-picture', defaultVal: false },
          { type: 'toggle', key: 'openEditor', labelZh: '录制后打开编辑器', labelEn: 'Open editor after recording', defaultVal: true },
          { type: 'toggle', key: 'autoZoom', labelZh: '自动添加缩放', labelEn: 'Auto add zoom', defaultVal: true },
          { type: 'toggle', key: 'showKeys', labelZh: '录制时显示按键', labelEn: 'Show keystrokes while recording', defaultVal: false },
        ],
      },
    ],
  },

  screenOCR: {
    subtitleZh: '选择屏幕上的一块区域，识别出的文字会被拷贝，随时可以粘贴。',
    subtitleEn: 'Select an area on screen and copy recognized text immediately.',
    sections: [
      {
        titleZh: '拷贝屏幕文字',
        titleEn: 'Copy Screen Text',
        controls: [
          { type: 'action', key: 'ocrNow', labelZh: '拷贝屏幕文字', labelEn: 'Copy Screen Text', hudZh: '已启动屏幕文字识别 (OCR)', hudEn: 'Started screen text OCR' },
          { type: 'toggle', key: 'removeBreaks', labelZh: '移除换行', labelEn: 'Remove line breaks', descZh: '移除识别文本中的换行，使拷贝的内容粘贴为一个段落。', descEn: 'Join recognized lines into a single paragraph.', defaultVal: false },
          { type: 'toggle', key: 'readQR', labelZh: '读取二维码', labelEn: 'Read QR codes', descZh: '如果所选区域包含二维码，会显示它的内容以便拷贝或打开。', descEn: 'Detect QR codes in the selected area.', defaultVal: true },
        ],
      },
    ],
  },

  colorPicker: {
    subtitleZh: '获取屏幕上任意像素的颜色，并以你喜欢的格式拷贝。',
    subtitleEn: 'Sample any pixel on screen and copy it in your preferred format.',
    sections: [
      {
        titleZh: '颜色吸管',
        titleEn: 'Color Picker',
        controls: [
          { type: 'action', key: 'pick', labelZh: '拾取颜色', labelEn: 'Pick Color', hudZh: '已启动像素吸管放大镜', hudEn: 'Started pixel color loupe' },
          {
            type: 'segment',
            key: 'format',
            labelZh: '拷贝格式',
            labelEn: 'Copy format',
            options: [
              { value: 'hex', zh: 'HEX', en: 'HEX' },
              { value: 'rgb', zh: 'RGB', en: 'RGB' },
              { value: 'hsl', zh: 'HSL', en: 'HSL' },
              { value: 'swiftui', zh: 'SwiftUI', en: 'SwiftUI' },
            ],
            defaultVal: 'hex',
          },
          { type: 'toggle', key: 'noHash', labelZh: '拷贝时不带 # 前缀', labelEn: 'Copy without # prefix', defaultVal: false },
        ],
      },
    ],
  },

  radialMenu: {
    subtitleZh: '在指针周围打开一个由常用操作组成的转盘。',
    subtitleEn: 'Open a radial wheel of favorite actions around your pointer.',
    sections: [
      {
        titleZh: '径向菜单',
        titleEn: 'Radial Menu',
        controls: [
          { type: 'toggle', key: 'enabled', labelZh: '使用径向菜单', labelEn: 'Use Radial Menu', defaultVal: false },
          {
            type: 'select',
            key: 'openMode',
            labelZh: '打开方式',
            labelEn: 'Open mode',
            options: [
              { value: 'both', zh: '按下或按住', en: 'Press or hold' },
              { value: 'press', zh: '按下保持打开', en: 'Press to stay open' },
              { value: 'hold', zh: '按住松开执行', en: 'Hold and release' },
            ],
            defaultVal: 'both',
          },
          {
            type: 'segment',
            key: 'position',
            labelZh: '打开位置',
            labelEn: 'Open at',
            options: [
              { value: 'pointer', zh: '指针处', en: 'At pointer' },
              { value: 'center', zh: '屏幕中央', en: 'Screen center' },
            ],
            defaultVal: 'pointer',
          },
          { type: 'action', key: 'tryIt', labelZh: '试一试', labelEn: 'Try It', hudZh: '已在指针处演示径向菜单', hudEn: 'Opened Radial Menu demo' },
        ],
      },
      {
        titleZh: '配置文件',
        titleEn: 'Profiles',
        controls: [
          {
            type: 'select',
            key: 'profile',
            labelZh: '配置',
            labelEn: 'Profile',
            options: [
              { value: 'general', zh: '通用', en: 'General' },
              { value: 'design', zh: '设计', en: 'Design' },
              { value: 'code', zh: '开发', en: 'Coding' },
            ],
            defaultVal: 'general',
          },
          { type: 'shortcut', key: 'hotkey', labelZh: '快捷键', labelEn: 'Shortcut', defaultVal: '⌃⌥⌘Space' },
          { type: 'toggle', key: 'fourFinger', labelZh: '用四指轻点打开', labelEn: 'Open with four-finger tap', defaultVal: false },
        ],
      },
    ],
  },

  // ── 声音 (Sound) ──────────────────────────────────────────────────────
  musicBlock: {
    pageTitleZh: '「音乐」App 拦截',
    pageTitleEn: 'Music App Blocker',
    subtitleZh: '媒体键不再意外打开系统「音乐」App。',
    subtitleEn: 'Stop media keys from unexpectedly launching Apple Music.',
    sections: [
      {
        titleZh: '媒体键',
        titleEn: 'Media Keys',
        controls: [
          { type: 'toggle', key: 'enabled', labelZh: '阻止媒体键打开音乐 App', labelEn: 'Stop media keys from opening Music', defaultVal: false },
          {
            type: 'select',
            key: 'replacement',
            labelZh: '改为打开',
            labelEn: 'Open instead',
            options: [
              { value: 'none', zh: '无', en: 'None' },
              { value: 'spotify', zh: 'Spotify', en: 'Spotify' },
              { value: 'netease', zh: '网易云音乐', en: 'NetEase Music' },
              { value: 'qqmusic', zh: 'QQ 音乐', en: 'QQ Music' },
            ],
            defaultVal: 'none',
          },
          { type: 'toggle', key: 'playAfter', labelZh: '打开替代 App 后播放', labelEn: 'Play after opening replacement', defaultVal: true },
        ],
      },
    ],
  },

  soundOutputSwitcher: {
    subtitleZh: '按一个快捷键在常用音频输出设备之间快速循环切换。',
    subtitleEn: 'Cycle through your favorite audio output devices with one shortcut.',
    sections: [
      {
        titleZh: '输出切换器',
        titleEn: 'Output Switcher',
        controls: [
          { type: 'toggle', key: 'enabled', labelZh: '用快捷键切换输出', labelEn: 'Switch outputs with shortcut', defaultVal: false },
          { type: 'shortcut', key: 'hotkey', labelZh: '快捷键', labelEn: 'Shortcut', defaultVal: '⌃⌥⌘S' },
        ],
      },
    ],
  },

  audioPriority: {
    subtitleZh: '连接设备时自动切换到最高优先级的音频输出和麦克风。',
    subtitleEn: 'Automatically switch to your highest-priority audio output and microphone when connected.',
    sections: [
      {
        titleZh: '音频输出优先级',
        titleEn: 'Output Priority',
        controls: [
          { type: 'toggle', key: 'outAuto', labelZh: '自动切换到最高优先级的音频输出', labelEn: 'Automatically switch to the highest-priority output', defaultVal: false },
        ],
      },
      {
        titleZh: '麦克风优先级',
        titleEn: 'Microphone Priority',
        controls: [
          { type: 'toggle', key: 'inAuto', labelZh: '自动切换到最高优先级的麦克风', labelEn: 'Automatically switch to the highest-priority microphone', defaultVal: false },
        ],
      },
    ],
  },

  typingSounds: {
    subtitleZh: '为按键和鼠标点击添加机械键盘音效，支持导入自定义音效包。',
    subtitleEn: 'Mechanical keyboard and mouse click sound packs with custom pack import.',
    sections: [
      {
        titleZh: '打字音效',
        titleEn: 'Typing Sounds',
        controls: [
          { type: 'toggle', key: 'enabled', labelZh: '打字音效', labelEn: 'Typing sounds', defaultVal: false },
          { type: 'slider', key: 'masterVol', labelZh: '总音量', labelEn: 'Overall volume', min: 0, max: 100, step: 5, unit: '%', defaultVal: 50 },
          { type: 'slider', key: 'kbVol', labelZh: '键盘音量', labelEn: 'Keyboard volume', min: 0, max: 100, step: 5, unit: '%', defaultVal: 100 },
          { type: 'slider', key: 'mouseVol', labelZh: '鼠标音量', labelEn: 'Mouse volume', min: 0, max: 100, step: 5, unit: '%', defaultVal: 100 },
          {
            type: 'select',
            key: 'output',
            labelZh: '输出设备',
            labelEn: 'Output device',
            options: [
              { value: 'system', zh: '跟随系统', en: 'Follow system' },
              { value: 'speakers', zh: 'MacBook Pro 扬声器', en: 'MacBook Pro Speakers' },
              { value: 'airpods', zh: 'AirPods Pro', en: 'AirPods Pro' },
            ],
            defaultVal: 'system',
          },
          { type: 'toggle', key: 'modifiers', labelZh: '播放修饰键音效', labelEn: 'Play modifier keys', defaultVal: false },
          { type: 'toggle', key: 'mouseClicks', labelZh: '播放鼠标点击音效', labelEn: 'Play mouse clicks', defaultVal: false },
          { type: 'toggle', key: 'pauseMedia', labelZh: '播放媒体时暂停', labelEn: 'Pause while media is playing', defaultVal: false },
          { type: 'toggle', key: 'showStatus', labelZh: '在菜单栏显示状态', labelEn: 'Show status in the menu bar', defaultVal: false },
          {
            type: 'select',
            key: 'kbPack',
            labelZh: '键盘音效包',
            labelEn: 'Keyboard sound pack',
            options: [
              { value: 'builtin', zh: '内置', en: 'Built-in' },
              { value: 'holy-panda', zh: 'Holy Panda (已导入)', en: 'Holy Panda (Imported)' },
            ],
            defaultVal: 'builtin',
          },
          {
            type: 'select',
            key: 'mousePack',
            labelZh: '鼠标音效包',
            labelEn: 'Mouse sound pack',
            options: [{ value: 'builtin', zh: '内置', en: 'Built-in' }],
            defaultVal: 'builtin',
          },
        ],
      },
    ],
  },

  micMute: {
    subtitleZh: '尝试打开可用的静音开关，并将可调的输入音量降至零。',
    subtitleEn: 'Mute available input switches and lower adjustable microphone volume to zero.',
    sections: [
      {
        titleZh: '静音麦克风',
        titleEn: 'Mute Microphone',
        controls: [
          { type: 'toggle', key: 'followCall', labelZh: '允许通话 App 取消麦克风静音', labelEn: 'Allow call apps to unmute the microphone', defaultVal: false },
          { type: 'toggle', key: 'menuBarIcon', labelZh: '功能开启时在菜单栏显示', labelEn: 'Show in the menu bar while Mic Mute is on', defaultVal: false },
          { type: 'toggle', key: 'global', labelZh: '全局快捷键', labelEn: 'Global shortcut', defaultVal: false },
          { type: 'shortcut', key: 'hotkey', labelZh: '快捷键', labelEn: 'Shortcut', defaultVal: '⌃⌥⌘M' },
        ],
      },
    ],
  },

  // ── 能耗与显示 (Energy & Display) ─────────────────────────────────────
  brightness: {
    pageTitleZh: '显示器',
    pageTitleEn: 'Displays',
    subtitleZh: '通过 DDC/CI 与软件调光统一控制内置与外接显示器亮度和扬声器音量。',
    subtitleEn: 'Control built-in and external display brightness and monitor speakers.',
    sections: [
      {
        titleZh: '显示器',
        titleEn: 'Displays',
        controls: [
          { type: 'toggle', key: 'enabled', labelZh: '控制显示器', labelEn: 'Control displays', defaultVal: true },
          { type: 'toggle', key: 'followPointer', labelZh: '亮度键跟随指针', labelEn: 'Brightness keys follow the pointer', defaultVal: false },
          {
            type: 'select',
            key: 'step',
            labelZh: '亮度键步长',
            labelEn: 'Brightness key steps',
            options: [
              { value: 'standard', zh: '标准', en: 'Standard' },
              { value: 'half', zh: '半步', en: 'Half steps' },
              { value: 'quarter', zh: '四分之一步', en: 'Quarter steps' },
            ],
            defaultVal: 'standard',
          },
          { type: 'toggle', key: 'shortcuts', labelZh: '使用显示器亮度快捷键', labelEn: 'Use display brightness shortcuts', defaultVal: false },
          { type: 'toggle', key: 'osd', labelZh: '调节亮度时显示百分比', labelEn: 'Show brightness when adjusting', defaultVal: false },
          { type: 'toggle', key: 'speakers', labelZh: '显示器扬声器', labelEn: 'Monitor speakers', defaultVal: false },
        ],
      },
      {
        titleZh: '显示器预设',
        titleEn: 'Display Presets',
        controls: [
          { type: 'action', key: 'savePreset', labelZh: '保存当前设置', labelEn: 'Save current setup', hudZh: '已保存当前显示器预设', hudEn: 'Saved current display preset' },
        ],
      },
    ],
  },

  extraBrightness: {
    subtitleZh: '在支持的 XDR / HDR 显示器上解锁超过系统上限的亮度。',
    subtitleEn: 'Unlock higher brightness on supported XDR/HDR displays.',
    sections: [
      {
        titleZh: '超亮度',
        titleEn: 'Extra Brightness',
        controls: [
          { type: 'toggle', key: 'enabled', labelZh: '超亮度', labelEn: 'Extra brightness', defaultVal: false },
          { type: 'slider', key: 'intensity', labelZh: '强度', labelEn: 'Intensity', min: 10, max: 100, step: 5, unit: '%', defaultVal: 100 },
        ],
      },
    ],
  },

  nightWarmth: {
    subtitleZh: '随日落与睡前日程自动调节屏幕色温，缓解夜间视觉疲劳。',
    subtitleEn: 'Automatically warm your screen from sunset to sunrise or on custom hours.',
    sections: [
      {
        titleZh: '日程与色温',
        titleEn: 'Schedule & Temperature',
        controls: [
          { type: 'toggle', key: 'enabled', labelZh: '夜间色温', labelEn: 'Night warmth', defaultVal: false },
          {
            type: 'segment',
            key: 'schedule',
            labelZh: '日程',
            labelEn: 'Schedule',
            options: [
              { value: 'sun', zh: '日落到日出', en: 'Sunset to sunrise' },
              { value: 'custom', zh: '自定义时段', en: 'Custom hours' },
            ],
            defaultVal: 'sun',
          },
          {
            type: 'select',
            key: 'dayKelvin',
            labelZh: '白天',
            labelEn: 'Daytime',
            options: [
              { value: '6500', zh: '6500 K', en: '6500 K' },
              { value: '5500', zh: '5500 K', en: '5500 K' },
            ],
            defaultVal: '6500',
          },
          {
            type: 'select',
            key: 'eveningKelvin',
            labelZh: '傍晚',
            labelEn: 'Evening',
            options: [
              { value: '4200', zh: '4200 K', en: '4200 K' },
              { value: '3400', zh: '3400 K', en: '3400 K' },
              { value: '2700', zh: '2700 K', en: '2700 K' },
            ],
            defaultVal: '3400',
          },
          { type: 'toggle', key: 'bedtime', labelZh: '睡前模式', labelEn: 'Bedtime', defaultVal: false },
          {
            type: 'select',
            key: 'transition',
            labelZh: '过渡',
            labelEn: 'Transition',
            options: [
              { value: 'slow', zh: '慢速，1 小时', en: 'Slow, one hour' },
              { value: 'fast', zh: '快速，20 秒', en: 'Fast, 20 seconds' },
            ],
            defaultVal: 'slow',
          },
        ],
      },
    ],
  },

  bluetoothSleep: {
    subtitleZh: 'Mac 睡眠时自动关闭蓝牙，避免合盖后意外唤醒或耗电。',
    subtitleEn: 'Turn off Bluetooth when your Mac sleeps to save battery and prevent wakeups.',
    sections: [
      {
        titleZh: '睡眠时的蓝牙',
        titleEn: 'Bluetooth on Sleep',
        controls: [
          { type: 'toggle', key: 'enabled', labelZh: 'Mac 进入睡眠时关闭蓝牙', labelEn: 'Turn Bluetooth off when the Mac sleeps', defaultVal: false },
          { type: 'toggle', key: 'restore', labelZh: 'Mac 唤醒时重新打开蓝牙', labelEn: 'Turn Bluetooth back on when the Mac wakes', defaultVal: true },
        ],
      },
    ],
  },

  chargeLimit: {
    subtitleZh: '将 Mac 电池电量维持在设定上限，延长长期插电使用时的电池寿命。',
    subtitleEn: 'Hold battery charging at a custom upper limit to preserve battery health.',
    sections: [
      {
        titleZh: '充电上限',
        titleEn: 'Charge Limit',
        controls: [
          { type: 'toggle', key: 'enabled', labelZh: '按上限保持电量', labelEn: 'Hold charging at a limit', defaultVal: false },
          { type: 'action', key: 'fullOnce', labelZh: '本次充满', labelEn: 'Charge to full once', hudZh: '已临时放开上限，本次将充至 100%', hudEn: 'Charging to 100% once' },
        ],
      },
    ],
  },

  // ── 窗口与程序坞 (Windows & Dock) ─────────────────────────────────────
  switcher: {
    pageTitleZh: '切换器',
    pageTitleEn: 'Switcher',
    subtitleZh: '按你的方式切换 App 和窗口。',
    subtitleEn: 'Switch between apps and windows your way.',
    sections: [
      {
        titleZh: '窗口切换器',
        titleEn: 'Window Switcher',
        controls: [
          { type: 'toggle', key: 'enabled', labelZh: '使用 Tina 切换器', labelEn: 'Use the Tina switcher', descZh: '在 App 和窗口之间切换，包括最小化窗口和同一 App 的多个窗口。', descEn: 'Switch apps and windows including minimized windows.', defaultVal: true },
          {
            type: 'segment',
            key: 'layout',
            labelZh: '布局',
            labelEn: 'Layout',
            options: [
              { value: 'previews', zh: '窗口预览', en: 'Window previews' },
              { value: 'icons', zh: '大图标', en: 'Large icons' },
              { value: 'simple', zh: '简单列表', en: 'Simple list' },
            ],
            defaultVal: 'previews',
          },
          { type: 'shortcut', key: 'appKey', labelZh: 'App', labelEn: 'Apps', defaultVal: '⌘Tab' },
          { type: 'shortcut', key: 'winKey', labelZh: '窗口', labelEn: 'Windows', defaultVal: '⌘`' },
          { type: 'toggle', key: 'allWin', labelZh: '所有窗口', labelEn: 'All windows', defaultVal: false },
          { type: 'toggle', key: 'takeOver', labelZh: '接管 macOS 的 ⌘Tab 和 ⌘`', labelEn: 'Replace macOS ⌘Tab and ⌘`', defaultVal: false },
        ],
      },
      {
        titleZh: '选项',
        titleEn: 'Options',
        controls: [
          { type: 'slider', key: 'delay', labelZh: '显示延迟', labelEn: 'Appearance delay', min: 0, max: 500, step: 25, unit: ' ms', defaultVal: 100 },
          { type: 'slider', key: 'maxCols', labelZh: '最大列数', labelEn: 'Maximum columns', min: 2, max: 10, step: 1, unit: '', defaultVal: 6 },
          { type: 'toggle', key: 'instant', labelZh: '即时选择', labelEn: 'Instant selection', defaultVal: false },
          { type: 'toggle', key: 'ignoreHover', labelZh: '悬停时不选择', labelEn: 'Ignore hover selection', defaultVal: false },
          { type: 'toggle', key: 'pinSearch', labelZh: '按 S 固定搜索', labelEn: 'Pin search with S', defaultVal: false },
          { type: 'toggle', key: 'onePerApp', labelZh: '每个 App 仅显示一项', labelEn: 'Show one entry per app', defaultVal: false },
          { type: 'toggle', key: 'fullscreen', labelZh: '显示全屏窗口', labelEn: 'Show fullscreen windows', defaultVal: true },
          {
            type: 'segment',
            key: 'minimized',
            labelZh: '最小化的窗口',
            labelEn: 'Minimized windows',
            options: [
              { value: 'normal', zh: '正常顺序', en: 'Normal' },
              { value: 'end', zh: '放到末尾', en: 'At end' },
              { value: 'hidden', zh: '隐藏', en: 'Hide' },
            ],
            defaultVal: 'normal',
          },
          {
            type: 'segment',
            key: 'previewSize',
            labelZh: '预览大小',
            labelEn: 'Preview size',
            options: [
              { value: 'small', zh: '小', en: 'Small' },
              { value: 'normal', zh: '正常', en: 'Normal' },
              { value: 'large', zh: '大', en: 'Large' },
              { value: 'xlarge', zh: '特大', en: 'XL' },
            ],
            defaultVal: 'normal',
          },
        ],
      },
    ],
  },

  dockPreview: {
    subtitleZh: '悬停在程序坞图标上时显示该 App 所有窗口的实时缩略图。',
    subtitleEn: 'Hover Dock icons to preview live thumbnails of all windows.',
    sections: [
      {
        titleZh: '程序坞预览',
        titleEn: 'Dock Preview',
        controls: [
          { type: 'toggle', key: 'enabled', labelZh: '在程序坞中预览窗口', labelEn: 'Preview windows from the Dock', defaultVal: false },
          { type: 'toggle', key: 'currentSpace', labelZh: '仅显示当前桌面', labelEn: 'Show only the current desktop', defaultVal: false },
          { type: 'slider', key: 'delay', labelZh: '打开延迟', labelEn: 'Open delay', min: 200, max: 900, step: 50, unit: ' ms', defaultVal: 200 },
          { type: 'slider', key: 'opacity', labelZh: '面板背景', labelEn: 'Panel background', min: 40, max: 100, step: 5, unit: '%', defaultVal: 100 },
          { type: 'toggle', key: 'quitOnClose', labelZh: '使用 × 按钮退出 App', labelEn: 'Quit the app with the × button', defaultVal: false },
          { type: 'toggle', key: 'keepDock', labelZh: '保持程序坞显示（实验性）', labelEn: 'Keep Dock visible (experimental)', defaultVal: false },
          { type: 'toggle', key: 'orderCreation', labelZh: '按创建时间排序窗口', labelEn: 'Order windows by creation time', defaultVal: false },
        ],
      },
    ],
  },

  dockClick: {
    subtitleZh: '点按程序坞图标以最小化、隐藏或在同 App 的多个窗口间切换。',
    subtitleEn: 'Click Dock icons to minimize, hide, or cycle windows.',
    sections: [
      {
        titleZh: '程序坞点按',
        titleEn: 'Dock Clicks',
        controls: [
          { type: 'toggle', key: 'minimize', labelZh: '点按程序坞图标最小化', labelEn: 'Click the Dock icon to minimize', defaultVal: false },
          { type: 'toggle', key: 'hide', labelZh: '点按程序坞图标隐藏 App', labelEn: 'Click the Dock icon to hide the app', defaultVal: false },
          { type: 'toggle', key: 'cycle', labelZh: '点按程序坞图标切换窗口', labelEn: 'Click the Dock icon to cycle windows', defaultVal: false },
        ],
      },
    ],
  },

  spacesOrder: {
    subtitleZh: '防止 macOS 根据最近使用情况自动重排桌面空间顺序。',
    subtitleEn: 'Keep macOS Spaces in a fixed order instead of auto-rearranging.',
    sections: [
      {
        titleZh: '固定空间顺序',
        titleEn: 'Fixed Spaces Order',
        controls: [
          { type: 'toggle', key: 'enabled', labelZh: '固定空间顺序', labelEn: 'Keep Spaces in a fixed order', defaultVal: false },
        ],
      },
    ],
  },

  launchpad: {
    subtitleZh: '经典全屏或面板样式的 App 启动台。',
    subtitleEn: 'Classic full-screen or panel-style app Launchpad.',
    sections: [
      {
        titleZh: '启动台',
        titleEn: 'Launchpad',
        controls: [
          { type: 'action', key: 'open', labelZh: '打开启动台', labelEn: 'Open Launchpad', hudZh: '已打开启动台 (⌃⌥⌘A)', hudEn: 'Opened Launchpad (⌃⌥⌘A)' },
          {
            type: 'segment',
            key: 'look',
            labelZh: '外观',
            labelEn: 'Look',
            options: [
              { value: 'fullScreen', zh: '全屏', en: 'Full screen' },
              { value: 'panel', zh: '面板', en: 'Panel' },
            ],
            defaultVal: 'fullScreen',
          },
          { type: 'toggle', key: 'global', labelZh: '全局快捷键', labelEn: 'Global shortcut', defaultVal: true },
          { type: 'shortcut', key: 'hotkey', labelZh: '快捷键', labelEn: 'Shortcut', defaultVal: '⌃⌥⌘A' },
          { type: 'action', key: 'addToDock', labelZh: '添加到程序坞', labelEn: 'Add to Dock', hudZh: '已将启动台添加到程序坞', hudEn: 'Added Launchpad to Dock' },
          { type: 'action', key: 'reset', labelZh: '重置布局', labelEn: 'Reset Layout', hudZh: '已重置启动台图标布局', hudEn: 'Reset Launchpad layout' },
        ],
      },
    ],
  },

  windowLayout: {
    subtitleZh: '用快捷键、屏幕边缘贴靠、拖动或自定义平铺区域排列窗口。',
    subtitleEn: 'Arrange windows with shortcuts, edge snapping, drag gestures, or custom tile zones.',
    sections: [
      {
        titleZh: '窗口拖动',
        titleEn: 'Window Dragging',
        controls: [
          { type: 'toggle', key: 'showInPanel', labelZh: '在面板中显示', labelEn: 'Show in panel', defaultVal: true },
          { type: 'toggle', key: 'stageManager', labelZh: '为台前调度预留空间', labelEn: 'Reserve space for Stage Manager', defaultVal: false },
          { type: 'toggle', key: 'edgeSnap', labelZh: '将窗口贴靠到屏幕边缘', labelEn: 'Snap windows at screen edges', defaultVal: false },
          { type: 'toggle', key: 'restoreOnDrag', labelZh: '拖离贴靠的窗口时恢复原来大小', labelEn: 'Restore size when dragging a snapped window away', defaultVal: false },
          { type: 'toggle', key: 'gesture', labelZh: '拖动以移动和调整大小', labelEn: 'Move and resize by dragging', defaultVal: false },
          { type: 'toggle', key: 'customZones', labelZh: '按住 Option (⌥) 时显示平铺区域', labelEn: 'Show tile zones while holding Option (⌥)', defaultVal: false },
        ],
      },
      {
        titleZh: '间距与快捷键',
        titleEn: 'Gaps & Shortcuts',
        controls: [
          {
            type: 'select',
            key: 'winGap',
            labelZh: '窗口间距',
            labelEn: 'Window gap',
            options: [
              { value: '0', zh: '无', en: 'None' },
              { value: '8', zh: '极小 (8 px)', en: 'Tiny (8 px)' },
              { value: '16', zh: '小 (16 px)', en: 'Small (16 px)' },
              { value: '32', zh: '中 (32 px)', en: 'Medium (32 px)' },
            ],
            defaultVal: '0',
          },
          {
            type: 'select',
            key: 'screenGap',
            labelZh: '屏幕边距',
            labelEn: 'Screen gap',
            options: [
              { value: '0', zh: '无', en: 'None' },
              { value: '8', zh: '极小 (8 px)', en: 'Tiny (8 px)' },
              { value: '16', zh: '小 (16 px)', en: 'Small (16 px)' },
              { value: '32', zh: '中 (32 px)', en: 'Medium (32 px)' },
            ],
            defaultVal: '0',
          },
          { type: 'toggle', key: 'shortcutsOn', labelZh: '快捷键', labelEn: 'Shortcuts', defaultVal: true },
          { type: 'shortcut', key: 'left', labelZh: '左半屏', labelEn: 'Left Half', defaultVal: '⌃⌥←' },
          { type: 'shortcut', key: 'right', labelZh: '右半屏', labelEn: 'Right Half', defaultVal: '⌃⌥→' },
          { type: 'shortcut', key: 'max', labelZh: '最大化', labelEn: 'Maximize', defaultVal: '⌃⌥↩' },
          { type: 'shortcut', key: 'center', labelZh: '居中', labelEn: 'Center', defaultVal: '⌃⌥C' },
        ],
      },
    ],
  },

  windowMaximizer: {
    subtitleZh: '将窗口左上角绿色按钮改为最大化而不是进入全屏。',
    subtitleEn: 'Make the green window button maximize instead of entering full screen.',
    sections: [
      {
        titleZh: '最大化窗口',
        titleEn: 'Maximize Windows',
        controls: [
          { type: 'toggle', key: 'enabled', labelZh: '最大化窗口', labelEn: 'Maximize windows', defaultVal: false },
          { type: 'toggle', key: 'stageManager', labelZh: '为台前调度预留空间', labelEn: 'Reserve space for Stage Manager', defaultVal: false },
        ],
      },
    ],
  },

  windowPinning: {
    subtitleZh: '将任意窗口悬浮置顶在其他应用之上。',
    subtitleEn: 'Pin any window floating above all other apps.',
    sections: [
      {
        titleZh: '窗口置顶',
        titleEn: 'Window Pinning',
        controls: [
          { type: 'toggle', key: 'enabled', labelZh: '将窗口固定在其他应用之上', labelEn: 'Pin windows above other apps', defaultVal: false },
          { type: 'action', key: 'pinNow', labelZh: '置顶一个窗口', labelEn: 'Pin a Window', hudZh: '请点按要置顶的窗口', hudEn: 'Click a window to pin' },
          { type: 'slider', key: 'fps', labelZh: '帧率', labelEn: 'Frame rate', min: 1, max: 60, step: 1, unit: ' 帧/秒', defaultVal: 30 },
          {
            type: 'segment',
            key: 'handoff',
            labelZh: '交还控制',
            labelEn: 'Hand off control',
            options: [
              { value: 'click', zh: '点击时', en: 'On click' },
              { value: 'hover', zh: '悬停时', en: 'On hover' },
            ],
            defaultVal: 'click',
          },
          { type: 'toggle', key: 'keepFocus', labelZh: '保持当前键盘焦点', labelEn: 'Keep keyboard focus where it is', defaultVal: true },
          { type: 'toggle', key: 'pauseHidden', labelZh: '源窗口隐藏时暂停', labelEn: 'Pause while the source is hidden', defaultVal: true },
        ],
      },
    ],
  },

  autoQuit: {
    subtitleZh: '关闭某个 App 的最后一个窗口时自动退出该 App。',
    subtitleEn: 'Automatically quit an app when its last window is closed.',
    sections: [
      {
        titleZh: '关闭时退出',
        titleEn: 'Quit on Close',
        controls: [
          { type: 'toggle', key: 'enabled', labelZh: 'App 最后一个窗口关闭时退出该 App', labelEn: 'Quit an app when its last window closes', defaultVal: false },
        ],
      },
    ],
  },

  // ── 鼠标与键盘 (Mouse & Keyboard) ─────────────────────────────────────
  scrollInverter: {
    subtitleZh: '独立反转鼠标滚轮方向，触控板仍保持 macOS 自然滚动。',
    subtitleEn: 'Invert mouse wheel direction while keeping trackpad natural scrolling intact.',
    sections: [
      {
        titleZh: '滚动',
        titleEn: 'Scrolling',
        controls: [
          { type: 'toggle', key: 'vert', labelZh: '反转垂直滚动', labelEn: 'Invert vertical scroll', defaultVal: false },
          { type: 'toggle', key: 'horiz', labelZh: '反转水平滚动', labelEn: 'Invert horizontal scroll', defaultVal: false },
        ],
      },
    ],
    noteZh: '触控板不受影响：仍保持 macOS 的自然滚动。',
    noteEn: 'Trackpad is unaffected and keeps macOS natural scrolling.',
  },

  scrollHorizontal: {
    subtitleZh: '仅按住所选修饰键，即可用鼠标的垂直滚轮进行水平滚动。其他组合键保持不变。',
    subtitleEn: 'Hold a modifier key to scroll horizontally with a vertical mouse wheel.',
    sections: [
      {
        titleZh: '按住按键横向滚动',
        titleEn: 'Hold Key for Horizontal Scroll',
        controls: [
          { type: 'toggle', key: 'enabled', labelZh: '按住按键横向滚动', labelEn: 'Hold key for horizontal scroll', defaultVal: false },
          {
            type: 'select',
            key: 'mod',
            labelZh: '修饰键',
            labelEn: 'Modifier key',
            options: [
              { value: 'shift', zh: '⇧ Shift', en: '⇧ Shift' },
              { value: 'option', zh: '⌥ Option', en: '⌥ Option' },
              { value: 'control', zh: '⌃ Control', en: '⌃ Control' },
            ],
            defaultVal: 'shift',
          },
        ],
      },
    ],
  },

  scrollZoom: {
    subtitleZh: 'Control + 滚动会缩放应用内容，而不是 macOS 屏幕。',
    subtitleEn: 'Hold a modifier and scroll to pinch-zoom app content.',
    sections: [
      {
        titleZh: '缩放',
        titleEn: 'Zoom',
        controls: [
          { type: 'toggle', key: 'enabled', labelZh: '捏合缩放', labelEn: 'Pinch to zoom', defaultVal: false },
          {
            type: 'select',
            key: 'mod',
            labelZh: '修饰键',
            labelEn: 'Modifier key',
            options: [
              { value: 'control', zh: '⌃ Control', en: '⌃ Control' },
              { value: 'option', zh: '⌥ Option', en: '⌥ Option' },
              { value: 'command', zh: '⌘ Command', en: '⌘ Command' },
            ],
            defaultVal: 'control',
          },
        ],
      },
    ],
  },

  middleClick: {
    subtitleZh: '用三根手指按下触控板，效果等同于鼠标滚轮点按：在新标签页中打开链接、关闭标签页，以及中键能做的一切。',
    subtitleEn: 'Three-finger trackpad press acts as a middle mouse click.',
    sections: [
      {
        titleZh: '触控板中键点按',
        titleEn: 'Trackpad Middle Click',
        controls: [
          { type: 'toggle', key: 'enabled', labelZh: '三指按下作为中键点按', labelEn: 'Three-finger click as middle click', defaultVal: false },
        ],
      },
    ],
  },

  focusFollowsMouse: {
    subtitleZh: '聚焦指针下方的窗口。',
    subtitleEn: 'Focus the window under your pointer.',
    sections: [
      {
        titleZh: '悬停聚焦',
        titleEn: 'Focus Follows Mouse',
        controls: [
          { type: 'toggle', key: 'enabled', labelZh: '悬停聚焦', labelEn: 'Focus follows mouse', defaultVal: false },
          { type: 'slider', key: 'delay', labelZh: '聚焦延迟', labelEn: 'Focus delay', min: 0, max: 500, step: 25, unit: ' ms', defaultVal: 120 },
          { type: 'toggle', key: 'raise', labelZh: '将窗口置前', labelEn: 'Raise window', defaultVal: false },
          { type: 'toggle', key: 'waitStop', labelZh: '指针停下后再聚焦', labelEn: 'Wait for pointer to stop', defaultVal: true },
        ],
      },
    ],
  },

  smoothScroll: {
    subtitleZh: '把鼠标滚轮的每一格变成短暂顺滑的滑动。触控板不受影响。',
    subtitleEn: 'Turn each mouse wheel notch into a brief smooth glide. Trackpad is unaffected.',
    sections: [
      {
        titleZh: '平滑滚动',
        titleEn: 'Smooth Scrolling',
        controls: [
          { type: 'toggle', key: 'enabled', labelZh: '平滑滚动', labelEn: 'Smooth scrolling', defaultVal: false },
        ],
      },
    ],
  },

  linearScroll: {
    subtitleZh: '无论转动多快，鼠标滚轮每一格都滚动相同的距离。触控板不受影响。',
    subtitleEn: 'Scroll a consistent distance per wheel notch regardless of speed.',
    sections: [
      {
        titleZh: '线性滚动',
        titleEn: 'Linear Scrolling',
        controls: [
          { type: 'toggle', key: 'enabled', labelZh: '线性滚动', labelEn: 'Linear scrolling', defaultVal: false },
          { type: 'slider', key: 'lines', labelZh: '每格滚动行数', labelEn: 'Lines per notch', min: 1, max: 12, step: 1, unit: ' 行', defaultVal: 3 },
        ],
      },
    ],
  },

  scrollSpeed: {
    subtitleZh: '滚动鼠标滚轮时只按住所选修饰键即可倍增滚动距离。触控板不受影响。',
    subtitleEn: 'Hold a modifier key while scrolling to multiply scroll distance.',
    sections: [
      {
        titleZh: '按住按键加快滚动',
        titleEn: 'Hold Key for Faster Scroll',
        controls: [
          { type: 'toggle', key: 'enabled', labelZh: '按住按键加快滚动', labelEn: 'Hold key for faster scroll', defaultVal: false },
          { type: 'slider', key: 'mult', labelZh: '速度倍率', labelEn: 'Multiplier', min: 2, max: 8, step: 1, unit: '×', defaultVal: 3 },
        ],
      },
    ],
  },

  mouseAcceleration: {
    subtitleZh: '移除已连接鼠标的指针加速。关闭此选项或退出 Tina 后，会恢复之前的设置。',
    subtitleEn: 'Remove pointer acceleration on connected mice. Restores on disable or quit.',
    sections: [
      {
        titleZh: '关闭鼠标加速',
        titleEn: 'Disable Mouse Acceleration',
        controls: [
          { type: 'toggle', key: 'enabled', labelZh: '关闭鼠标加速', labelEn: 'Disable mouse acceleration', defaultVal: false },
        ],
      },
    ],
  },

  mouseNavigation: {
    subtitleZh: '将鼠标的后退和前进按钮转换为 Finder、浏览器和兼容 App 的导航命令。',
    subtitleEn: 'Map mouse side buttons to Back and Forward in Finder, browsers, and compatible apps.',
    sections: [
      {
        titleZh: '导航',
        titleEn: 'Navigation',
        controls: [
          { type: 'toggle', key: 'enabled', labelZh: '使用侧键后退和前进', labelEn: 'Use side buttons for Back and Forward', defaultVal: false },
        ],
      },
    ],
  },

  mouseButtonShortcuts: {
    subtitleZh: '每个额外按键或侧滚轮方向都可以替你按下一组按键。设有快捷键期间，它不再执行原来的功能。',
    subtitleEn: 'Assign keyboard shortcuts or Space switching to extra mouse buttons.',
    sections: [
      {
        titleZh: '鼠标按键快捷键',
        titleEn: 'Mouse Button Shortcuts',
        controls: [
          { type: 'toggle', key: 'extra', labelZh: '将额外按键用作快捷键', labelEn: 'Use extra buttons as shortcuts', defaultVal: false },
          { type: 'toggle', key: 'spaces', labelZh: '拖动按键切换桌面', labelEn: 'Drag button to switch Spaces', descZh: '按住所选按键并拖动：向左或向右切换桌面，向上打开调度中心，向下打开应用程序窗口。', descEn: 'Hold and drag to switch Spaces or open Mission Control.', defaultVal: false },
        ],
      },
    ],
  },

  mouseClickDebounce: {
    subtitleZh: '忽略磨损鼠标按键产生的快速多余点击，不延迟正常点击。',
    subtitleEn: 'Ignore rapid double-clicks from worn mouse switches without delaying normal clicks.',
    sections: [
      {
        titleZh: '点击防抖',
        titleEn: 'Click Debounce',
        controls: [
          { type: 'toggle', key: 'enabled', labelZh: '点击防抖', labelEn: 'Click debounce', defaultVal: false },
          { type: 'slider', key: 'windowMs', labelZh: '防抖窗口', labelEn: 'Debounce window', min: 10, max: 120, step: 5, unit: ' ms', defaultVal: 45 },
        ],
      },
    ],
  },

  quitWindowProtection: {
    subtitleZh: '可单独配置每个快捷键。仅在完成选定的确认操作后才执行原操作。',
    subtitleEn: 'Configure confirmation for ⌘Q and ⌘W independently to prevent accidental quits.',
    sections: [
      {
        titleZh: '⌘Q',
        titleEn: '⌘Q',
        controls: [
          { type: 'toggle', key: 'protectQ', labelZh: '保护此快捷键', labelEn: 'Protect this shortcut', defaultVal: false },
          {
            type: 'select',
            key: 'modeQ',
            labelZh: '确认模式',
            labelEn: 'Confirmation mode',
            options: [
              { value: 'hold', zh: '按住以确认', en: 'Hold to confirm' },
              { value: 'double', zh: '连按两次', en: 'Double-press' },
              { value: 'modifier', zh: '添加修饰键', en: 'Extra modifier' },
            ],
            defaultVal: 'hold',
          },
          { type: 'slider', key: 'holdQ', labelZh: '按住时长', labelEn: 'Hold duration', min: 250, max: 2000, step: 50, unit: ' ms', defaultVal: 800 },
          { type: 'toggle', key: 'visualQ', labelZh: '显示视觉反馈', labelEn: 'Show visual feedback', defaultVal: true },
        ],
      },
      {
        titleZh: '⌘W',
        titleEn: '⌘W',
        controls: [
          { type: 'toggle', key: 'protectW', labelZh: '保护此快捷键', labelEn: 'Protect this shortcut', defaultVal: false },
          {
            type: 'select',
            key: 'modeW',
            labelZh: '确认模式',
            labelEn: 'Confirmation mode',
            options: [
              { value: 'hold', zh: '按住以确认', en: 'Hold to confirm' },
              { value: 'double', zh: '连按两次', en: 'Double-press' },
            ],
            defaultVal: 'hold',
          },
        ],
      },
    ],
  },

  keyboardDebounce: {
    subtitleZh: '过滤过快的重复按键，修复机械键盘按键双击连击问题。',
    subtitleEn: 'Filter rapid unintended repeat keypresses from chattering keys.',
    sections: [
      {
        titleZh: '按键防抖',
        titleEn: 'Key Debounce',
        controls: [
          { type: 'toggle', key: 'enabled', labelZh: '过滤重复按键', labelEn: 'Filter repeated keys', defaultVal: false },
          { type: 'slider', key: 'globalMs', labelZh: '全局窗口', labelEn: 'Global window', min: 5, max: 120, step: 5, unit: ' ms', defaultVal: 5 },
        ],
      },
    ],
    noteZh: '指定按键：单个按键的值会覆盖全局窗口，使用 0 ms 可不再过滤该按键。',
    noteEn: 'Per-key overrides take precedence over the global window; 0 ms disables filtering for that key.',
  },

  superKey: {
    subtitleZh: '按住大写锁定作为组合修饰键，单独轻按执行其他操作。',
    subtitleEn: 'Hold Caps Lock as a combo modifier; tap alone for another action.',
    sections: [
      {
        titleZh: '超级键',
        titleEn: 'Super Key',
        controls: [
          { type: 'toggle', key: 'enabled', labelZh: '启用超级键', labelEn: 'Enable Super Key', defaultVal: false },
          {
            type: 'select',
            key: 'tap',
            labelZh: '单独轻按',
            labelEn: 'Tap alone',
            options: [
              { value: 'none', zh: '什么都不做', en: 'Do nothing' },
              { value: 'caps', zh: '开关大写', en: 'Toggle Caps Lock' },
              { value: 'input', zh: '切换输入法；长按开关大写锁定', en: 'Switch input source; hold for Caps Lock' },
              { value: 'esc', zh: '按下 Escape', en: 'Press Escape' },
              { value: 'layout', zh: '纠正最后一个单词或所选文本的布局', en: 'Fix layout of last word or selection' },
            ],
            defaultVal: 'esc',
          },
        ],
      },
    ],
  },

  layoutFix: {
    subtitleZh: '在用错布局输入单词后，或选中文本时，轻按触发键。再按一次换到下一个布局；最后一次恢复原文。',
    subtitleEn: 'Tap the trigger key after typing in the wrong keyboard layout to convert the word.',
    sections: [
      {
        titleZh: '键盘布局纠正',
        titleEn: 'Keyboard Layout Fix',
        controls: [
          { type: 'toggle', key: 'enabled', labelZh: '纠正用错布局输入的单词', labelEn: 'Fix words typed in the wrong layout', defaultVal: false },
          {
            type: 'segment',
            key: 'trigger',
            labelZh: '触发键',
            labelEn: 'Trigger key',
            options: [
              { value: 'rightOpt', zh: '轻按右侧 ⌥', en: 'Right ⌥' },
              { value: 'leftOpt', zh: '轻按左侧 ⌥', en: 'Left ⌥' },
              { value: 'doubleShift', zh: '连按两次 ⇧', en: 'Double ⇧' },
            ],
            defaultVal: 'rightOpt',
          },
        ],
      },
    ],
  },

  autoInputSource: {
    subtitleZh: '切换 App 时自动切换到对应输入法，并在光标附近显示轻量提示。',
    subtitleEn: 'Automatically switch input source per app with an optional cursor indicator.',
    sections: [
      {
        titleZh: '自动切换输入法',
        titleEn: 'Auto Input Source',
        controls: [
          { type: 'toggle', key: 'enabled', labelZh: '自动切换输入法', labelEn: 'Auto input source', defaultVal: true },
        ],
      },
      {
        titleZh: '输入法提示',
        titleEn: 'Indicator',
        controls: [
          { type: 'toggle', key: 'indicator', labelZh: '输入法切换提示', labelEn: 'Show switch indicator', defaultVal: true },
          { type: 'toggle', key: 'onlyChanged', labelZh: '仅在输入法发生改变时提示', labelEn: 'Only show when input source changes', defaultVal: true },
          { type: 'toggle', key: 'preferCaret', labelZh: '优先在文本光标位置显示', labelEn: 'Prefer showing near text cursor', defaultVal: true },
          {
            type: 'segment',
            key: 'duration',
            labelZh: '提示窗口显示时间',
            labelEn: 'Indicator duration',
            options: [
              { value: '1', zh: '1秒', en: '1s' },
              { value: '2', zh: '2秒', en: '2s' },
              { value: '3', zh: '3秒', en: '3s' },
              { value: '5', zh: '5秒', en: '5s' },
            ],
            defaultVal: '2',
          },
          {
            type: 'segment',
            key: 'style',
            labelZh: '提示窗口样式',
            labelEn: 'Indicator style',
            options: [
              { value: 'both', zh: '图标加文字', en: 'Icon & text' },
              { value: 'icon', zh: '仅图标', en: 'Icon only' },
              { value: 'text', zh: '仅文字', en: 'Text only' },
            ],
            defaultVal: 'both',
          },
          {
            type: 'segment',
            key: 'size',
            labelZh: '提示框尺寸',
            labelEn: 'Indicator size',
            options: [
              { value: 'normal', zh: '正常', en: 'Normal' },
              { value: 'medium', zh: '中等', en: 'Medium' },
              { value: 'large', zh: '超大', en: 'Large' },
            ],
            defaultVal: 'normal',
          },
        ],
      },
      {
        titleZh: '全局默认',
        titleEn: 'Global Defaults',
        controls: [
          {
            type: 'select',
            key: 'firstActivate',
            labelZh: 'App 启动后首次激活',
            labelEn: 'First activation after launch',
            options: [
              { value: 'abc', zh: 'ABC', en: 'ABC' },
              { value: 'pinyin', zh: '简体拼音', en: 'Pinyin - Simplified' },
              { value: 'keep', zh: '保持上次输入法', en: 'Keep last used' },
            ],
            defaultVal: 'abc',
          },
        ],
      },
    ],
  },

  textSnippets: {
    subtitleZh: '在任何地方输入触发词，它就会变成对应文本。一切都只在这台 Mac 上。',
    subtitleEn: 'Type a trigger anywhere to expand it into text. Everything stays on this Mac.',
    sections: [
      {
        titleZh: '文本片段',
        titleEn: 'Text Snippets',
        controls: [
          { type: 'toggle', key: 'expand', labelZh: '输入时展开片段', labelEn: 'Expand snippets as you type', defaultVal: true },
          { type: 'toggle', key: 'menu', labelZh: '从菜单打开片段', labelEn: 'Open snippets from menu', descZh: '按下快捷键会打开一个可搜索的菜单。选中的片段会直接输入到光标所在位置。', descEn: 'Open a searchable picker at your cursor.', defaultVal: false },
          { type: 'shortcut', key: 'hotkey', labelZh: '片段快捷菜单', labelEn: 'Snippet menu shortcut', defaultVal: '⌃⌥⌘L' },
        ],
      },
    ],
    noteZh: '变量：{{date}}、{{time}}、{{datetime}}、{{clipboard}}',
    noteEn: 'Variables: {{date}}, {{time}}, {{datetime}}, {{clipboard}}',
  },

  // ── 文件 (Files) ──────────────────────────────────────────────────────
  clipboardHistory: {
    subtitleZh: '保存拷贝过的文本、图片和文件，方便之后再次使用。所有内容都保存在本机，可随时清除。',
    subtitleEn: 'Save copied text, images, and files locally for instant reuse.',
    sections: [
      {
        titleZh: '剪贴板历史',
        titleEn: 'Clipboard History',
        controls: [
          { type: 'toggle', key: 'enabled', labelZh: '保存剪贴板历史', labelEn: 'Save clipboard history', defaultVal: true },
          { type: 'toggle', key: 'hotkeyOn', labelZh: '历史快捷键', labelEn: 'History shortcut', defaultVal: true },
          { type: 'shortcut', key: 'hotkey', labelZh: '快捷键', labelEn: 'Shortcut', defaultVal: '⇧⌘V' },
          {
            type: 'segment',
            key: 'layout',
            labelZh: '历史布局',
            labelEn: 'History layout',
            options: [
              { value: 'cards', zh: '卡片', en: 'Cards' },
              { value: 'list', zh: '列表', en: 'List' },
            ],
            defaultVal: 'cards',
          },
        ],
      },
      {
        titleZh: '存储与隐私',
        titleEn: 'Storage & Privacy',
        controls: [
          { type: 'toggle', key: 'images', labelZh: '同时保存拷贝的图片和文件', labelEn: 'Also save copied images and files', defaultVal: true },
          {
            type: 'select',
            key: 'limit',
            labelZh: '数量上限',
            labelEn: 'Limit',
            options: [
              { value: '50', zh: '50', en: '50' },
              { value: '250', zh: '250', en: '250' },
              { value: '1000', zh: '1000', en: '1000' },
              { value: '0', zh: '无限制', en: 'Unlimited' },
            ],
            defaultVal: '0',
          },
          {
            type: 'select',
            key: 'retention',
            labelZh: '项目保留时间',
            labelEn: 'Keep items for',
            options: [
              { value: '1', zh: '1 天', en: '1 day' },
              { value: '7', zh: '7 天', en: '7 days' },
              { value: '30', zh: '30 天', en: '30 days' },
              { value: '0', zh: '永久', en: 'Forever' },
            ],
            defaultVal: '0',
          },
          { type: 'toggle', key: 'skipSensitive', labelZh: '跳过疑似敏感文本', labelEn: 'Skip text that looks sensitive', defaultVal: true },
          { type: 'toggle', key: 'pasteImgFile', labelZh: '将拷贝的图片粘贴为文件', labelEn: 'Paste copied images as files', defaultVal: false },
          { type: 'action', key: 'clearUnpinned', labelZh: '清除未固定项目', labelEn: 'Clear unpinned', hudZh: '已清除所有未固定的剪贴板记录', hudEn: 'Cleared unpinned clipboard items' },
        ],
      },
    ],
  },

  pastePlain: {
    subtitleZh: '粘贴拷贝的内容时去除颜色、字体和格式。原始内容仍保留在剪贴板中。',
    subtitleEn: 'Strip colors, fonts, and formatting when pasting. Original remains in clipboard.',
    sections: [
      {
        titleZh: '粘贴为纯文本',
        titleEn: 'Paste as Plain Text',
        controls: [
          { type: 'toggle', key: 'enabled', labelZh: '粘贴为纯文本', labelEn: 'Paste as plain text', defaultVal: false },
          { type: 'shortcut', key: 'hotkey', labelZh: '快捷键', labelEn: 'Shortcut', defaultVal: '⌥⇧⌘V' },
        ],
      },
    ],
  },

  finderCutPaste: {
    subtitleZh: '在访达中使用熟悉的 ⌘X 和 ⌘V 剪切并移动文件。',
    subtitleEn: 'Use familiar ⌘X and ⌘V to cut and move files in Finder.',
    sections: [
      {
        titleZh: '剪切和粘贴',
        titleEn: 'Cut & Paste',
        controls: [
          { type: 'toggle', key: 'enabled', labelZh: '在访达中剪切和粘贴文件', labelEn: 'Cut & paste files in Finder', defaultVal: false },
          { type: 'toggle', key: 'floating', labelZh: '显示浮动面板', labelEn: 'Show floating panel', defaultVal: true },
        ],
      },
    ],
  },

  finderRename: {
    subtitleZh: '在访达中按 F2 或自定义快捷键快速重命名所选文件。',
    subtitleEn: 'Press F2 or a custom shortcut to rename selected files in Finder.',
    sections: [
      {
        titleZh: '重命名快捷键',
        titleEn: 'Rename Shortcut',
        controls: [
          { type: 'toggle', key: 'enabled', labelZh: '使用快捷键重命名', labelEn: 'Use a shortcut to rename', defaultVal: false },
          { type: 'shortcut', key: 'hotkey', labelZh: '重命名', labelEn: 'Rename', defaultVal: 'F2' },
        ],
      },
    ],
  },

  finderNewFile: {
    subtitleZh: '在访达右键菜单与工具栏中直接新建文本、Markdown、代码或自定义模板文件。',
    subtitleEn: 'Create text, Markdown, code, or custom template files from Finder.',
    sections: [
      {
        titleZh: '新建文件',
        titleEn: 'New File',
        controls: [
          { type: 'toggle', key: 'enabled', labelZh: '启用新建文件', labelEn: 'Enable New File', defaultVal: false },
          { type: 'action', key: 'restoreToolbar', labelZh: '恢复工具栏按钮', labelEn: 'Restore toolbar button', hudZh: '已恢复访达工具栏按钮', hudEn: 'Restored Finder toolbar button' },
          { type: 'action', key: 'addDoc', labelZh: '添加文档模板', labelEn: 'Add document', hudZh: '已添加自定义文档模板 (.md)', hudEn: 'Added custom document template (.md)' },
        ],
      },
    ],
  },

  shelf: {
    subtitleZh: '用于拖放文件的临时区域，晃动鼠标或按住 Shift 即可呼出。',
    subtitleEn: 'A temporary shelf for dragging files across apps and Spaces.',
    sections: [
      {
        titleZh: '暂存架',
        titleEn: 'Shelf',
        controls: [
          { type: 'toggle', key: 'enabled', labelZh: '用于拖放文件的临时区域', labelEn: 'Temporary area for dragging files', defaultVal: false },
          {
            type: 'segment',
            key: 'openIn',
            labelZh: '打开位置',
            labelEn: 'Where things open',
            options: [
              { value: 'island', zh: 'Dynamic Island', en: 'Dynamic Island' },
              { value: 'window', zh: '单独窗口', en: 'Separate window' },
            ],
            defaultVal: 'island',
          },
          { type: 'toggle', key: 'shortcutOn', labelZh: '暂存架快捷键', labelEn: 'Shelf shortcut', defaultVal: true },
          { type: 'shortcut', key: 'hotkey', labelZh: '快捷键', labelEn: 'Shortcut', defaultVal: '⌃⌥⌘D' },
          { type: 'toggle', key: 'shake', labelZh: '拖动时晃动鼠标打开', labelEn: 'Open by shaking the mouse while dragging', defaultVal: true },
          { type: 'toggle', key: 'shift', labelZh: '拖动时按下 Shift 键打开', labelEn: 'Open by pressing Shift while dragging', defaultVal: false },
          { type: 'toggle', key: 'menuBarDrop', labelZh: '将拖动的文件保留在菜单栏', labelEn: 'Keep dragged files in the menu bar', defaultVal: true },
          { type: 'toggle', key: 'edge', labelZh: '靠近屏幕边缘时打开', labelEn: 'Open near a screen edge', defaultVal: false },
        ],
      },
      {
        titleZh: '使用后',
        titleEn: 'After Use',
        controls: [
          { type: 'toggle', key: 'closeAfter', labelZh: '拖放到其他 App 后关闭', labelEn: 'Close after dropping into another app', defaultVal: false },
          { type: 'toggle', key: 'removeAfter', labelZh: '拖放后移除项目', labelEn: 'Remove items after dropping', defaultVal: true },
          { type: 'toggle', key: 'clearClose', labelZh: '关闭时清空', labelEn: 'Clear when closed', defaultVal: false },
        ],
      },
    ],
  },

  mediaTools: {
    pageTitleZh: '媒体',
    pageTitleEn: 'Media',
    subtitleZh: '本地处理视频压缩、GIF 制作、图像转换和文字识别。本地。无网络。',
    subtitleEn: 'Compress video, make GIFs, convert images, and extract text. Local. No network.',
    sections: [
      {
        titleZh: '媒体工具',
        titleEn: 'Media Tools',
        controls: [
          {
            type: 'segment',
            key: 'tool',
            labelZh: '工具',
            labelEn: 'Tool',
            options: [
              { value: 'video', zh: '视频', en: 'Video' },
              { value: 'gif', zh: 'GIF', en: 'GIF' },
              { value: 'image', zh: '图像', en: 'Image' },
              { value: 'text', zh: '文字', en: 'Text' },
            ],
            defaultVal: 'video',
          },
          {
            type: 'segment',
            key: 'compression',
            labelZh: '压缩',
            labelEn: 'Compression',
            options: [
              { value: 'low', zh: '低', en: 'Low' },
              { value: 'medium', zh: '中', en: 'Medium' },
              { value: 'high', zh: '高', en: 'High' },
            ],
            defaultVal: 'medium',
          },
          { type: 'toggle', key: 'stripMeta', labelZh: '移除元数据', labelEn: 'Remove metadata', defaultVal: true },
          { type: 'toggle', key: 'loopGif', labelZh: '循环 GIF', labelEn: 'Loop GIF', defaultVal: true },
        ],
      },
    ],
  },

  urlCleaner: {
    subtitleZh: '拷贝链接时自动剔除 utm_*、fbclid、gclid 等追踪参数。',
    subtitleEn: 'Automatically strip utm_*, fbclid, gclid, and other tracking parameters on copy.',
    sections: [
      {
        titleZh: '清理 URL',
        titleEn: 'Clean URL',
        controls: [
          { type: 'toggle', key: 'enabled', labelZh: '拷贝时自动清理 URL', labelEn: 'Clean URLs as you copy them', defaultVal: true },
        ],
      },
    ],
  },

  // ── App 管理 (App Management) ─────────────────────────────────────────
  appUpdates: {
    subtitleZh: '统一检查 Homebrew、App Store 和独立安装的 macOS 应用更新。',
    subtitleEn: 'Check updates across Homebrew, App Store, and standalone macOS apps.',
    sections: [
      {
        titleZh: '在后台检查',
        titleEn: 'Check in the Background',
        controls: [
          { type: 'action', key: 'checkNow', labelZh: '立即检查', labelEn: 'Check now', hudZh: '检查完成：发现 2 个可更新的应用', hudEn: 'Check complete: 2 updates available' },
          {
            type: 'segment',
            key: 'freq',
            labelZh: '检查频率',
            labelEn: 'Frequency',
            options: [
              { value: 'off', zh: '关闭', en: 'Off' },
              { value: 'daily', zh: '每天', en: 'Every day' },
              { value: 'weekly', zh: '每周', en: 'Every week' },
            ],
            defaultVal: 'off',
          },
          { type: 'toggle', key: 'notify', labelZh: '有 App 可以更新时通知我', labelEn: 'Tell me when an app has an update', defaultVal: true },
        ],
      },
      {
        titleZh: '来源',
        titleEn: 'Sources',
        controls: [
          { type: 'toggle', key: 'brew', labelZh: '包含 Homebrew App', labelEn: 'Include Homebrew apps', defaultVal: true },
          { type: 'toggle', key: 'mas', labelZh: '包含 App Store 的 App', labelEn: 'Include apps from the App Store', defaultVal: true },
          { type: 'toggle', key: 'other', labelZh: '包含其他已安装的 App', labelEn: 'Include other installed apps', defaultVal: true },
          { type: 'toggle', key: 'inPanel', labelZh: '在面板中显示', labelEn: 'Show in panel', defaultVal: true },
        ],
      },
    ],
  },

  cleaner: {
    subtitleZh: '清理 Mac 缓存、日志、被遗忘的截图与开发构建产物。',
    subtitleEn: 'Clean up caches, logs, forgotten screenshots, and stale build artifacts.',
    sections: [
      {
        titleZh: '自动清理与规则',
        titleEn: 'Automatic Cleanup & Rules',
        controls: [
          {
            type: 'select',
            key: 'autoClean',
            labelZh: '自动清理',
            labelEn: 'Automatic cleanup',
            options: [
              { value: 'off', zh: '关闭', en: 'Off' },
              { value: 'daily', zh: '每天', en: 'Daily' },
              { value: 'weekly', zh: '每周', en: 'Weekly' },
            ],
            defaultVal: 'off',
          },
          {
            type: 'select',
            key: 'screenshots',
            labelZh: '被遗忘的截图',
            labelEn: 'Forgotten screenshots',
            options: [
              { value: '0', zh: '关闭', en: 'Off' },
              { value: '14', zh: '14 天后', en: 'After 14 days' },
              { value: '30', zh: '30 天后', en: 'After 30 days' },
              { value: '90', zh: '90 天后', en: 'After 90 days' },
            ],
            defaultVal: '30',
          },
          {
            type: 'select',
            key: 'archives',
            labelZh: '发布归档',
            labelEn: 'Release archives',
            options: [
              { value: '0', zh: '关闭', en: 'Off' },
              { value: '30', zh: '早于 30 天', en: 'Older than 30 days' },
              { value: '90', zh: '早于 90 天', en: 'Older than 90 days' },
            ],
            defaultVal: '90',
          },
          { type: 'toggle', key: 'whatsapp', labelZh: 'WhatsApp 下载', labelEn: 'WhatsApp downloads', defaultVal: false },
        ],
      },
    ],
  },

  homebrew: {
    subtitleZh: '可视化搜索、安装、更新与卸载 Homebrew Cask 和 Formula。',
    subtitleEn: 'Search, install, update, and uninstall Homebrew Casks and Formulae.',
    sections: [
      {
        titleZh: 'Homebrew',
        titleEn: 'Homebrew',
        controls: [
          {
            type: 'segment',
            key: 'filter',
            labelZh: '筛选',
            labelEn: 'Filter',
            options: [
              { value: 'all', zh: '全部', en: 'All' },
              { value: 'cask', zh: 'Cask', en: 'Casks' },
              { value: 'formula', zh: 'Formula', en: 'Formulae' },
            ],
            defaultVal: 'all',
          },
          { type: 'toggle', key: 'groupDeps', labelZh: '将依赖项分组', labelEn: 'Group dependencies', defaultVal: true },
          { type: 'action', key: 'updateBrew', labelZh: '更新 Homebrew', labelEn: 'Update Homebrew', hudZh: 'Homebrew 索引已更新至最新', hudEn: 'Updated Homebrew formulae index' },
        ],
      },
    ],
  },

  uninstaller: {
    subtitleZh: '彻底清理 App 本体及其在 Application Support、Caches、Preferences 中的残留文件。',
    subtitleEn: 'Completely remove apps along with their caches, preferences, and support files.',
    sections: [
      {
        titleZh: '卸载器',
        titleEn: 'Uninstaller',
        controls: [
          { type: 'action', key: 'chooseApp', labelZh: '选择 App…', labelEn: 'Choose app…', hudZh: '将 App 拖到这里即可扫描残留文件', hudEn: 'Drag an app here to scan leftovers' },
          { type: 'toggle', key: 'inCmdBar', labelZh: '在命令栏中显示', labelEn: 'Show in Command Bar', defaultVal: false },
          { type: 'toggle', key: 'watchTrash', labelZh: '将 App 移到废纸篓时提供清理', labelEn: 'Offer cleanup when an app is moved to the Trash', defaultVal: false },
        ],
      },
    ],
  },

  killProcess: {
    subtitleZh: '按 CPU、内存和 PID 查看运行中的进程，一键结束或强制结束无响应进程。',
    subtitleEn: 'Inspect running processes by CPU, memory, and PID and terminate unresponsive ones.',
    sections: [
      {
        titleZh: '结束进程',
        titleEn: 'Kill Process',
        controls: [
          { type: 'toggle', key: 'groupRelated', labelZh: '合并相关进程', labelEn: 'Group related processes', defaultVal: true },
          { type: 'toggle', key: 'inCmdBar', labelZh: '在命令栏中显示', labelEn: 'Show in Command Bar', defaultVal: true },
        ],
      },
    ],
  },

  portManager: {
    subtitleZh: '实时查看本机监听端口、协议、进程名与 PID，快速释放被占用的开发端口。',
    subtitleEn: 'Browse local listening ports, protocols, processes, and PIDs, and free busy ports.',
    sections: [
      {
        titleZh: '端口管理器',
        titleEn: 'Port Manager',
        controls: [
          { type: 'action', key: 'refresh', labelZh: '刷新', labelEn: 'Refresh', hudZh: '已刷新当前监听端口列表', hudEn: 'Refreshed listening ports' },
        ],
      },
    ],
  },

  hostsProfiles: {
    subtitleZh: '像 SwitchHosts 一样管理多套本地 /etc/hosts 配置，支持语法高亮与即时切换。',
    subtitleEn: 'Manage multiple /etc/hosts profiles with syntax highlighting and instant switching.',
    sections: [
      {
        titleZh: 'hosts 配置',
        titleEn: 'Hosts Profiles',
        controls: [
          { type: 'toggle', key: 'wrap', labelZh: '自动换行', labelEn: 'Wrap lines', defaultVal: true },
          { type: 'action', key: 'newProfile', labelZh: '新建配置', labelEn: 'New profile', hudZh: '已新建本地 hosts 配置', hudEn: 'Created new hosts profile' },
        ],
      },
    ],
  },
}
