import { copy } from '../desktop/copy'

export interface MacStrings {
  finder: string
  file: string
  edit: string
  view: string
  go: string
  window: string
  help: string
  aboutTina: string
  tinaSettings: string
  downloadTina: string
  github: string
  resetDesktop: string
  keepAwake: string
  keepAwakeOff: string
  keepAwakeOn: string
  keepAwakeDesc: string
  keepAwakeLid: string
  keepAwakeLidDesc: string
  systemMonitor: string
  volumeMixer: string
  totp: string
  organizer: string
  utilities: string
  aiAgents: string
  nowPlaying: string
  timer: string
  controlCenter: string
  wifi: string
  bluetooth: string
  airdrop: string
  contactsOnly: string
  display: string
  sound: string
  darkMode: string
  lightMode: string
  sequoiaDark: string
  sequoiaLight: string
  quit: string
  copied: string
  hoverToReveal: string
  clickToCopy: string
  exportJson: string
  importJson: string
  exportedNotice: string
  importedNotice: string
  session: string
  week: string
  spending: string
  today: string
  activeNow: string
  trend: string
  captionsOverlay: string
  liveCaptions: string
  windowGroups: string
  featureHub: string
  installedCount: string
  allFeatures: string
  changelog: string
  privacy: string
  openFullDocs: string
  clickToToggle: string
  normalSleep: string
  awakeFor: string
  dragHint: string
}

const zhHans: MacStrings = {
  finder: '访达',
  file: '文件',
  edit: '编辑',
  view: '显示',
  go: '前往',
  window: '窗口',
  help: '帮助',
  aboutTina: '关于 Tina',
  tinaSettings: 'Tina 设置',
  downloadTina: '下载 Tina',
  github: 'GitHub',
  resetDesktop: '重置桌面',
  keepAwake: '保持唤醒',
  keepAwakeOff: 'Mac 按正常节能规则运行',
  keepAwakeOn: '已阻止系统自动休眠',
  keepAwakeDesc: '点击时长立即生效，再次点击停止',
  keepAwakeLid: '合盖保持运行',
  keepAwakeLidDesc: '仅首次需要管理员密码授权',
  systemMonitor: '系统监控',
  volumeMixer: '音量混音器',
  totp: '验证码',
  organizer: '菜单栏整理',
  utilities: '实用工具',
  aiAgents: 'AI Agents',
  nowPlaying: '正在播放',
  timer: '计时器',
  controlCenter: '控制中心',
  wifi: 'Wi-Fi',
  bluetooth: '蓝牙',
  airdrop: '隔空投送',
  contactsOnly: '仅限联系人',
  display: '显示器亮度',
  sound: '声音',
  darkMode: '深色模式',
  lightMode: '浅色模式',
  sequoiaDark: 'Sequoia 深色',
  sequoiaLight: 'Sequoia 浅色',
  quit: '退出',
  copied: '已复制验证码',
  hoverToReveal: '悬停显示验证码',
  clickToCopy: '点击复制',
  exportJson: '导出 JSON',
  importJson: '导入备份',
  exportedNotice: '已导出未加密 JSON 备份（演示）',
  importedNotice: '已导入示例验证码（跳过重复项）',
  session: '本轮额度',
  week: '本周额度',
  spending: '今日用量',
  today: '今天',
  activeNow: '运行中',
  trend: '趋势',
  captionsOverlay: '实时字幕浮层',
  liveCaptions: '实时字幕',
  windowGroups: '窗口组',
  featureHub: '功能中心',
  installedCount: '已安装',
  allFeatures: '全部功能',
  changelog: '更新日志',
  privacy: '隐私',
  openFullDocs: '打开完整文档页',
  clickToToggle: '点击切换',
  normalSleep: '正常休眠',
  awakeFor: '保持唤醒',
  dragHint: '双击桌面图标或点击顶部菜单栏 / 刘海灵动岛体验 Tina',
}

const zhTW: MacStrings = {
  ...zhHans,
  finder: 'Finder',
  file: '檔案',
  edit: '編輯',
  view: '顯示方式',
  go: '前往',
  window: '視窗',
  help: '輔助說明',
  aboutTina: '關於 Tina',
  tinaSettings: 'Tina 設定',
  downloadTina: '下載 Tina',
  resetDesktop: '重設桌面',
  keepAwake: '保持喚醒',
  keepAwakeOff: 'Mac 依正常節能規則運作',
  keepAwakeOn: '已防止系統自動睡眠',
  keepAwakeDesc: '按一下時間立即開始，再按一下停止',
  keepAwakeLid: '闔蓋保持運作',
  keepAwakeLidDesc: '僅首次需要管理員密碼授權',
  systemMonitor: '系統監控',
  volumeMixer: '音量混音器',
  totp: '驗證碼',
  organizer: '選單列整理',
  utilities: '實用工具',
  nowPlaying: '播放中',
  timer: '計時器',
  controlCenter: '控制中心',
  bluetooth: '藍牙',
  airdrop: 'AirDrop',
  contactsOnly: '僅限聯絡人',
  display: '顯示器亮度',
  sound: '聲音',
  darkMode: '深色模式',
  lightMode: '淺色模式',
  sequoiaDark: 'Sequoia 深色',
  sequoiaLight: 'Sequoia 淺色',
  quit: '結束',
  copied: '已複製驗證碼',
  hoverToReveal: '移入顯示驗證碼',
  clickToCopy: '按一下複製',
  exportJson: '匯出 JSON',
  importJson: '匯入備份',
  exportedNotice: '已匯出未加密 JSON 備份（示範）',
  importedNotice: '已匯入範例驗證碼',
  session: '本輪額度',
  week: '本週額度',
  spending: '今日用量',
  today: '今天',
  activeNow: '執行中',
  trend: '趨勢',
  captionsOverlay: '即時字幕浮層',
  liveCaptions: '即時字幕',
  windowGroups: '視窗群組',
  featureHub: '功能中心',
  installedCount: '已安裝',
  allFeatures: '全部功能',
  changelog: '更新紀錄',
  privacy: '隱私',
  openFullDocs: '開啟完整文件頁',
  clickToToggle: '按一下切換',
  normalSleep: '正常睡眠',
  awakeFor: '保持喚醒',
  dragHint: '按一下頂部選單列、瀏海動態島或右側桌面圖示體驗 Tina',
}

const enUS: MacStrings = {
  finder: 'Finder',
  file: 'File',
  edit: 'Edit',
  view: 'View',
  go: 'Go',
  window: 'Window',
  help: 'Help',
  aboutTina: 'About Tina',
  tinaSettings: 'Tina Settings',
  downloadTina: 'Download Tina',
  github: 'GitHub',
  resetDesktop: 'Reset Desktop',
  keepAwake: 'Keep Awake',
  keepAwakeOff: 'The Mac follows its normal energy rules',
  keepAwakeOn: 'Preventing idle display & system sleep',
  keepAwakeDesc: 'Click a chip to start. Click it again to stop',
  keepAwakeLid: 'Keep going with the lid closed',
  keepAwakeLidDesc: 'Asks for administrator password once',
  systemMonitor: 'System Monitor',
  volumeMixer: 'Volume Mixer',
  totp: 'Verification Codes',
  organizer: 'Menu Bar Organizer',
  utilities: 'Utilities',
  aiAgents: 'AI Agents',
  nowPlaying: 'Now Playing',
  timer: 'Timer',
  controlCenter: 'Control Center',
  wifi: 'Wi-Fi',
  bluetooth: 'Bluetooth',
  airdrop: 'AirDrop',
  contactsOnly: 'Contacts Only',
  display: 'Display',
  sound: 'Sound',
  darkMode: 'Dark Mode',
  lightMode: 'Light Mode',
  sequoiaDark: 'Sequoia Dark',
  sequoiaLight: 'Sequoia Light',
  quit: 'Quit',
  copied: 'Verification code copied',
  hoverToReveal: 'Hover to reveal',
  clickToCopy: 'Click to copy',
  exportJson: 'Export JSON',
  importJson: 'Import Backup',
  exportedNotice: 'Exported unencrypted JSON backup (demo)',
  importedNotice: 'Imported sample codes (duplicates skipped)',
  session: 'Session',
  week: 'Week',
  spending: 'Spending',
  today: 'Today',
  activeNow: 'Now',
  trend: 'Trend',
  captionsOverlay: 'Live Captions Overlay',
  liveCaptions: 'Live Captions',
  windowGroups: 'Window Groups',
  featureHub: 'Feature Hub',
  installedCount: 'Installed',
  allFeatures: 'All Features',
  changelog: 'Changelog',
  privacy: 'Privacy',
  openFullDocs: 'Open full documentation',
  clickToToggle: 'Click to toggle',
  normalSleep: 'Normal sleep',
  awakeFor: 'Awake',
  dragHint: 'Click the Menu Bar icon, top Notch Island, or Desktop icons to try Tina',
}

export function macCopy(locale: string) {
  const base = copy(locale)
  const extra =
    locale === 'zh-Hans'
      ? zhHans
      : locale === 'zh-TW' || locale === 'zh-HK'
        ? zhTW
        : enUS
  return { ...base, ...extra }
}

export type MacCopy = ReturnType<typeof macCopy>
