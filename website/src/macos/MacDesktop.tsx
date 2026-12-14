import { useEffect, useRef, useState, type ReactNode } from 'react'
import {
  Wifi,
  Bluetooth,
  Headphones,
  RefreshCw,
  ChevronLeft,
  ChevronRight,
  SlidersHorizontal,
  Settings,
  Download,
  KeyRound,
  Sparkles,
  Captions,
  AppWindow,
  Globe,
  Sun,
  Moon,
  Volume2,
  CheckCircle2,
  Share2,
} from 'lucide-react'
import { macCopy } from './i18n'
import DynamicIsland, { type IslandTab, type MixerChannel } from './DynamicIsland'
import MenuBarPopover, { type PopoverTab, type TOTPItem } from './MenuBarPopover'
import SettingsWindow, {
  type CatalogFeature,
  type ChangelogVersion,
  type GuideArticle,
  type IslandSize,
  type MonitorMetricsState,
  type MonitorStyle,
  type SettingsPageId,
  type TinaAppearance,
} from './SettingsWindow'
import './macos.css'
import './tina-surface.css'

export interface LocaleLink {
  code: string
  label: string
  href: string
}

export interface MacDesktopProps {
  locale: string
  base: string
  icon: string
  repo: string
  downloadURL: string
  version: string
  localeLinks: LocaleLink[]
  features: CatalogFeature[]
  presets: Record<string, string[]>
  articles: GuideArticle[]
  changelog: ChangelogVersion[]
}

type WindowId = 'settings' | 'groups'

function demoTotpCode(seed: number, step: number) {
  const n = Math.abs(Math.imul(seed ^ step, 2654435761)) % 1_000_000
  return String(n).padStart(6, '0')
}

function formatClock(date: Date, locale: string) {
  try {
    return new Intl.DateTimeFormat(locale, {
      weekday: 'short',
      month: 'short',
      day: 'numeric',
      hour: '2-digit',
      minute: '2-digit',
    }).format(date)
  } catch {
    return date.toLocaleTimeString([], { hour: '2-digit', minute: '2-digit' })
  }
}

function DraggableWindow({
  title,
  initialPos,
  size,
  zIndex,
  onFocus,
  onClose,
  children,
}: {
  title: string
  initialPos: { x: number; y: number }
  size: { w: number; h: number }
  zIndex: number
  onFocus: () => void
  onClose: () => void
  children: ReactNode
}) {
  const [pos, setPos] = useState(initialPos)
  const [max, setMax] = useState(false)
  const dragRef = useRef<{ ox: number; oy: number } | null>(null)

  return (
    <div
      className="mac-window"
      data-max={max}
      role="dialog"
      aria-label={title}
      style={{
        left: pos.x,
        top: pos.y,
        width: `min(${size.w}px, calc(100vw - 24px))`,
        height: `min(${size.h}px, calc(100dvh - 120px))`,
        zIndex,
      }}
      onPointerDownCapture={onFocus}
    >
      <div
        className="mac-win-titlebar"
        onPointerDown={(e) => {
          if (max || (e.target as Element).closest('button')) return
          e.currentTarget.setPointerCapture(e.pointerId)
          dragRef.current = { ox: e.clientX - pos.x, oy: e.clientY - pos.y }
        }}
        onPointerMove={(e) => {
          if (!dragRef.current) return
          const nx = Math.max(8, Math.min(window.innerWidth - 200, e.clientX - dragRef.current.ox))
          const ny = Math.max(32, Math.min(window.innerHeight - 120, e.clientY - dragRef.current.oy))
          setPos({ x: nx, y: ny })
        }}
        onLostPointerCapture={() => {
          dragRef.current = null
        }}
      >
        <div className="mac-traffic">
          <button className="t-close" aria-label="Close" onClick={onClose}>
            ×
          </button>
          <button className="t-min" aria-label="Minimize" onClick={onClose}>
            −
          </button>
          <button className="t-max" aria-label="Zoom" onClick={() => setMax(!max)}>
            +
          </button>
        </div>
        <div className="mac-win-title">{title}</div>
      </div>
      {children}
    </div>
  )
}

export default function MacDesktop({
  locale,
  base,
  icon,
  repo,
  downloadURL,
  version,
  localeLinks,
  features,
  presets,
  articles,
  changelog,
}: MacDesktopProps) {
  const l = macCopy(locale)

  // Desktop environment state
  const [theme, setTheme] = useState<'dark' | 'light'>('dark')
  const [brightness, setBrightness] = useState(100)
  const [warmth, setWarmth] = useState(0)
  const [masterSound, setMasterSound] = useState(72)
  const [wifiOn, setWifiOn] = useState(true)
  const [btOn, setBtOn] = useState(true)
  const [clock, setClock] = useState(() => new Date())
  const [selectedIcon, setSelectedIcon] = useState<string | null>(null)

  // Menu bar overlays
  const [appleMenuOpen, setAppleMenuOpen] = useState(false)
  const [langMenuOpen, setLangMenuOpen] = useState(false)
  const [ccOpen, setCcOpen] = useState(false)
  const [popoverOpen, setPopoverOpen] = useState(false)
  const [popoverTab, setPopoverTab] = useState<PopoverTab>('awake')
  const [menuIconsVisible, setMenuIconsVisible] = useState(true)

  // Dynamic Island state
  const [islandOpen, setIslandOpen] = useState(false)
  const [islandTab, setIslandTab] = useState<IslandTab>('agents')
  const [agentElapsed, setAgentElapsed] = useState(2)
  const [timerSeconds, setTimerSeconds] = useState(300)
  const [timerRunning, setTimerRunning] = useState(false)
  const [musicPlaying, setMusicPlaying] = useState(true)

  // Tina feature states
  const [awakeDuration, setAwakeDuration] = useState<string | null>(null)
  const [lidClosed, setLidClosed] = useState(false)
  const [captionsOn, setCaptionsOn] = useState(false)
  const [captionIndex, setCaptionIndex] = useState(0)
  // Default installed features: essential preset + flagship showcase tools
  const [installed, setInstalled] = useState<string[]>(() => [
    ...new Set([
      ...(presets.essential ?? []),
      'notch',
      'totpAuthenticator',
      'menuBarOrganizer',
      'mixer',
      'captions',
      'keepAwake',
      'fanControl',
    ]),
  ])
  const [channels, setChannels] = useState<MixerChannel[]>([
    { id: 'music', name: 'Music', level: 82, muted: false },
    { id: 'safari', name: 'Safari', level: 100, muted: false },
    { id: 'discord', name: 'Discord', level: 145, muted: false },
  ])

  // TOTP demo accounts
  const [totpStep, setTotpStep] = useState(() => Math.floor(Date.now() / 30000))
  const [totpRemaining, setTotpRemaining] = useState(() => 30 - (Math.floor(Date.now() / 1000) % 30))
  const [totpSeeds, setTotpSeeds] = useState([
    { id: 'gh', name: 'GitHub - jerry', issuer: 'GitHub', secret: 'JBSWY3DPEHPK3PXP', seed: 104729, shortcut: '⇧⌘1' },
    { id: 'cf', name: 'Cloudflare', issuer: 'Cloudflare', secret: 'KRUGS4ZANFZSAYJA', seed: 224737, shortcut: '⇧⌘2' },
    { id: 'aws', name: 'AWS Root', issuer: 'Amazon', secret: 'MZXW6YTBOI======', seed: 350377, shortcut: '⇧⌘3' },
  ])

  const totpItems: TOTPItem[] = totpSeeds.map((item) => ({
    ...item,
    code: demoTotpCode(item.seed, totpStep),
  }))

  // Tina-native settings state (1:1 with real Tina app)
  const [tinaAppearance, setTinaAppearance] = useState<TinaAppearance>('system')
  const [launchAtLogin, setLaunchAtLogin] = useState(false)
  const [keepAwakeHotkeyOn, setKeepAwakeHotkeyOn] = useState(false)
  const [monitorMetrics, setMonitorMetrics] = useState<MonitorMetricsState>({
    cpu: true,
    memory: true,
    network: true,
    disk: true,
    gpu: false,
    battery: false,
  })
  const [monitorStyle, setMonitorStyle] = useState<MonitorStyle>('bars')
  const [panelTabsEnabled, setPanelTabsEnabled] = useState<Record<string, boolean>>({
    awake: true,
    captions: true,
    mixer: true,
    monitor: true,
    totp: true,
    organizer: true,
    tools: true,
  })
  const [menuBarIconChoice, setMenuBarIconChoice] = useState('tina')
  const [islandEnabled, setIslandEnabled] = useState(true)
  const [islandSize, setIslandSize] = useState<IslandSize>('spacious')
  const [islandGlass, setIslandGlass] = useState(false)

  // Open windows & z-order
  const [openWindows, setOpenWindows] = useState<WindowId[]>([])
  const [settingsSection, setSettingsSection] = useState<SettingsPageId>('general')
  const [settingsPos, setSettingsPos] = useState({ x: 180, y: 54 })
  const [settingsMax, setSettingsMax] = useState(false)
  const settingsDragRef = useRef<{ ox: number; oy: number } | null>(null)
  const [hud, setHud] = useState<string | null>(null)

  const effectiveTinaTheme: 'light' | 'dark' =
    tinaAppearance === 'system' ? theme : tinaAppearance

  const showHud = (message: string) => {
    setHud(message)
  }

  useEffect(() => {
    if (!hud) return
    const id = setTimeout(() => setHud(null), 2200)
    return () => clearTimeout(id)
  }, [hud])

  // Live 1s clock, agent elapsed, TOTP countdown, timer
  useEffect(() => {
    const id = setInterval(() => {
      const now = new Date()
      setClock(now)
      setAgentElapsed((v) => v + 1)
      const sec = Math.floor(now.getTime() / 1000)
      setTotpRemaining(30 - (sec % 30))
      setTotpStep(Math.floor(sec / 30))
      setTimerSeconds((prev) => (timerRunning && prev > 0 ? prev - 1 : prev))
    }, 1000)
    return () => clearInterval(id)
  }, [timerRunning])

  useEffect(() => {
    if (!captionsOn) return
    const id = setInterval(() => setCaptionIndex((i) => (i + 1) % 3), 3600)
    return () => clearInterval(id)
  }, [captionsOn])

  // Handle URL hash shortcuts like #totp, #island, #organizer, #mixer, #captions
  useEffect(() => {
    const applyHash = () => {
      const hash = location.hash.slice(1)
      if (hash === 'island') {
        setIslandOpen(true)
      } else if (hash === 'organizer') {
        setPopoverTab('organizer')
        setPopoverOpen(true)
      } else if (hash === 'mixer') {
        setPopoverTab('mixer')
        setPopoverOpen(true)
      } else if (hash === 'captions') {
        setCaptionsOn(true)
      } else if (hash === 'window-groups') {
        openWindow('groups')
      } else if (hash === 'presets' || hash === 'settings') {
        openSettings('features')
      }
    }
    applyHash()
    window.addEventListener('hashchange', applyHash)
    return () => window.removeEventListener('hashchange', applyHash)
  }, [])

  function closeAllOverlays() {
    setAppleMenuOpen(false)
    setLangMenuOpen(false)
    setCcOpen(false)
    setPopoverOpen(false)
    setIslandOpen(false)
  }

  function openWindow(id: WindowId) {
    setOpenWindows((prev) => [...prev.filter((w) => w !== id), id])
  }

  function closeWindow(id: WindowId) {
    setOpenWindows((prev) => prev.filter((w) => w !== id))
  }

  function openSettings(section?: SettingsPageId) {
    if (section) setSettingsSection(section)
    if (typeof window !== 'undefined' && !openWindows.includes('settings')) {
      setSettingsPos({
        x: Math.max(20, Math.floor(window.innerWidth / 2 - 460)),
        y: 48,
      })
    }
    openWindow('settings')
  }

  function updateChannel(id: string, patch: Partial<MixerChannel>) {
    setChannels((prev) => prev.map((c) => (c.id === id ? { ...c, ...patch } : c)))
  }

  function copyTOTP(item: TOTPItem) {
    navigator.clipboard?.writeText(item.code).catch(() => {})
    showHud(`${l.copied}: ${item.code.slice(0, 3)} ${item.code.slice(3)}`)
  }

  function exportTOTP() {
    const payload = {
      version: 1,
      accounts: totpSeeds.map(({ name, issuer, secret, shortcut }) => ({
        name,
        issuer,
        secret,
        algorithm: 'SHA1',
        digits: 6,
        period: 30,
        shortcut,
      })),
    }
    const blob = new Blob([JSON.stringify(payload, null, 2)], { type: 'application/json' })
    const url = URL.createObjectURL(blob)
    const a = document.createElement('a')
    a.href = url
    a.download = 'Tina Verification Codes.json'
    a.click()
    URL.revokeObjectURL(url)
    showHud(l.exportedNotice)
  }

  function importSampleTOTP() {
    setTotpSeeds((prev) => {
      if (prev.some((x) => x.id === 'npm')) return prev
      return [
        ...prev,
        {
          id: 'npm',
          name: 'npm - release',
          issuer: 'npm',
          secret: 'NBSWY3DPEB3W64TMMQ',
          seed: 479909,
          shortcut: '⇧⌘4',
        },
      ]
    })
    showHud(l.importedNotice)
  }

  function resetDesktop() {
    closeAllOverlays()
    setOpenWindows([])
    setTheme('dark')
    setBrightness(100)
    setAwakeDuration(null)
    setCaptionsOn(false)
    setMenuIconsVisible(true)
    setSelectedIcon(null)
    showHud(l.resetDesktop)
  }

  const captionLines = [
    {
      en: 'Tina keeps every macOS utility inside one lightweight menu bar app.',
      zh: 'Tina 把常用的 macOS 实用工具整合进一个轻量的菜单栏应用。',
    },
    {
      en: 'Verification codes stay in local 0600 storage with zero Keychain password prompts.',
      zh: '验证码密钥保存在本地私有文件中，升级重启不再弹出钥匙串密码。',
    },
    {
      en: 'Open the top Notch to monitor Claude & Codex quotas, timers, and per-app audio.',
      zh: '点击顶部刘海即可查看 Claude/Codex 额度、计时器与独立应用混音。',
    },
  ]

  const activeAppName = openWindows.at(-1) === 'settings' ? l.tinaSettings : l.finder

  return (
    <div
      className="mac-screen"
      data-theme={theme}
      onClick={(e) => {
        if ((e.target as Element).closest('.mac-menubar, .mac-menu-dropdown, .mac-popover, .mac-cc, .mac-notch-anchor')) {
          return
        }
        closeAllOverlays()
        if (!(e.target as Element).closest('.mac-desk-icon')) {
          setSelectedIcon(null)
        }
      }}
    >
      {/* Sequoia Wallpaper */}
      <div className="mac-wallpaper" aria-hidden="true">
        <svg className="mac-wallpaper-waves" viewBox="0 0 1600 900" preserveAspectRatio="none">
          <defs>
            <linearGradient id="waveA" x1="0" y1="0" x2="1" y2="1">
              <stop offset="0%" stopColor="rgba(196,181,253,0.42)" />
              <stop offset="50%" stopColor="rgba(244,114,182,0.34)" />
              <stop offset="100%" stopColor="rgba(56,189,248,0.38)" />
            </linearGradient>
            <filter id="glow">
              <feGaussianBlur stdDeviation="8" result="b" />
              <feMerge>
                <feMergeNode in="b" />
                <feMergeNode in="SourceGraphic" />
              </feMerge>
            </filter>
          </defs>
          <path
            d="M-80 210 C 380 90, 620 420, 1080 280 C 1320 205, 1480 80, 1680 40"
            fill="none"
            stroke="url(#waveA)"
            strokeWidth="2.5"
            filter="url(#glow)"
          />
          <path
            d="M-80 390 C 340 240, 650 560, 1120 410 C 1380 325, 1510 190, 1680 140"
            fill="none"
            stroke="url(#waveA)"
            strokeWidth="3.2"
            filter="url(#glow)"
          />
          <path
            d="M-80 560 C 320 430, 680 700, 1180 530 C 1410 450, 1520 340, 1680 290"
            fill="none"
            stroke="url(#waveA)"
            strokeWidth="2.2"
            filter="url(#glow)"
          />
        </svg>
      </div>

      {/* Display Brightness & Night Warmth Overlays */}
      <div
        className="mac-dimmer"
        style={{ opacity: Math.max(0, (100 - brightness) / 140) }}
        aria-hidden="true"
      />
      {warmth > 0 && (
        <div
          className="mac-dimmer"
          style={{
            background: '#ff9500',
            mixBlendMode: 'multiply',
            opacity: warmth / 220,
          }}
          aria-hidden="true"
        />
      )}

      {/* Authentic 28px macOS 15 Top Menu Bar */}
      <header className="mac-menubar" role="menubar">
        <div className="mac-menubar-left">
          <button
            className="mac-mb-item mac-mb-icon"
            aria-label="Apple menu"
            aria-expanded={appleMenuOpen}
            onClick={() => {
              const next = !appleMenuOpen
              closeAllOverlays()
              setAppleMenuOpen(next)
            }}
          >
            <svg width="13" height="15" viewBox="0 0 20 24" fill="currentColor" aria-hidden="true">
              <path d="M14.6.5c.1 1.3-.5 2.7-1.3 3.7-.9 1-2.1 1.7-3.4 1.6-.1-1.3.5-2.7 1.3-3.6C12 1.3 13.4.6 14.6.5ZM19.4 17c-.5 1.3-.8 2-1.5 3.1-1 1.5-2.4 3.5-4.1 3.5-1.5 0-2-1-4-1s-2.6 1-4 1c-1.8 0-3.1-1.9-4.1-3.4C-1 16-.8 9.8 2.4 7.5c2.1-1.6 4-1.3 6.2-.5.7.3 1 .4 1.5.4.6 0 1.4-.4 2.6-.8 2.3-.8 4.7.1 6 1.8-4.1 2.6-3.4 7.3.7 8.6Z" />
            </svg>
          </button>
          <button className="mac-mb-item mac-mb-bold" onClick={() => openSettings('features')}>
            {activeAppName}
          </button>
          {[l.file, l.edit, l.view, l.go, l.window, l.help].map((label) => (
            <button
              key={label}
              className="mac-mb-item mac-mb-appmenu"
              onClick={() => openSettings(label === l.help ? 'guide' : 'features')}
            >
              {label}
            </button>
          ))}
        </div>

        <div className="mac-menubar-right">
          {/* Menu Bar Organizer collapsible icons */}
          <div className="mac-mb-extra" data-collapsed={!menuIconsVisible}>
            <span className="mac-mb-item mac-mb-icon" title="Sync">
              <RefreshCw size={13} />
            </span>
            <span className="mac-mb-item mac-mb-icon" title="Headphones">
              <Headphones size={13} />
            </span>
            <span className="mac-mb-item mac-mb-icon" title="Bluetooth">
              <Bluetooth size={13} />
            </span>
          </div>
          <button
            className="mac-mb-item mac-mb-icon"
            aria-label={l.organizer}
            title={l.organizer}
            onClick={() => setMenuIconsVisible(!menuIconsVisible)}
          >
            {menuIconsVisible ? <ChevronRight size={13} /> : <ChevronLeft size={13} />}
          </button>

          {/* Tina Status Icon + Live Bar/Numeric Gauges (1:1 with real Tina) */}
          <button
            className="mac-mb-item mac-mb-tina"
            aria-label={`Tina: ${awakeDuration ? `${l.awakeFor} ${awakeDuration}` : l.normalSleep}`}
            aria-expanded={popoverOpen}
            onClick={() => {
              const next = !popoverOpen
              closeAllOverlays()
              setPopoverOpen(next)
            }}
          >
            <img src={icon} alt="Tina" />
            {awakeDuration && <span className="mac-mb-dot" />}
            {monitorStyle === 'bars' ? (
              <span className="tina-live-bars">
                {monitorMetrics.cpu && (
                  <span className="tina-bar-gauge">
                    <em>CPU</em>
                    <i>
                      <b style={{ height: '38%', background: '#38bdf8' }} />
                    </i>
                  </span>
                )}
                {monitorMetrics.memory && (
                  <span className="tina-bar-gauge">
                    <em>RAM</em>
                    <i>
                      <b style={{ height: '64%', background: '#fbbf24' }} />
                    </i>
                  </span>
                )}
                {monitorMetrics.network && <span className="tina-net-readout">↓19K ↑14K</span>}
                {monitorMetrics.disk && (
                  <span className="tina-bar-gauge">
                    <em>DSK</em>
                    <i>
                      <b style={{ height: '78%', background: '#ef4444' }} />
                    </i>
                  </span>
                )}
              </span>
            ) : (
              <span className="tina-net-readout" style={{ marginLeft: 4 }}>
                {monitorMetrics.cpu ? 'CPU 42% ' : ''}
                {monitorMetrics.memory ? 'RAM 61% ' : ''}
                {monitorMetrics.network ? '↓19K ' : ''}
                {monitorMetrics.disk ? 'DSK 78%' : ''}
              </span>
            )}
          </button>

          {/* Language Switcher */}
          <button
            className="mac-mb-item"
            aria-label={l.language}
            aria-expanded={langMenuOpen}
            onClick={() => {
              const next = !langMenuOpen
              closeAllOverlays()
              setLangMenuOpen(next)
            }}
          >
            <Globe size={13} />
            <span style={{ fontSize: 11.5 }}>{locale === 'zh-Hans' ? '中文' : locale.split('-')[0].toUpperCase()}</span>
          </button>

          {/* Control Center */}
          <button
            className="mac-mb-item mac-mb-icon"
            aria-label={l.controlCenter}
            aria-expanded={ccOpen}
            onClick={() => {
              const next = !ccOpen
              closeAllOverlays()
              setCcOpen(next)
            }}
          >
            <SlidersHorizontal size={13} />
          </button>

          {/* Live macOS Clock */}
          <span className="mac-mb-clock">{formatClock(clock, locale)}</span>
        </div>
      </header>

      {/* Apple Menu Dropdown */}
      {appleMenuOpen && (
        <div className="mac-menu-dropdown" style={{ left: 10 }}>
          <button
            className="mac-menu-row"
            onClick={() => {
              setAppleMenuOpen(false)
              openSettings('changelog')
            }}
          >
            <span>{l.aboutTina}</span>
            <kbd>{version}</kbd>
          </button>
          <div className="mac-menu-sep" />
          <button
            className="mac-menu-row"
            onClick={() => {
              setAppleMenuOpen(false)
              openSettings('features')
            }}
          >
            <span>{l.tinaSettings}…</span>
            <kbd>⌘,</kbd>
          </button>
          <button
            className="mac-menu-row"
            onClick={() => {
              setTheme(theme === 'dark' ? 'light' : 'dark')
              setAppleMenuOpen(false)
            }}
          >
            <span>{theme === 'dark' ? l.lightMode : l.darkMode}</span>
          </button>
          <div className="mac-menu-sep" />
          <a className="mac-menu-row" href={downloadURL}>
            <span>{l.downloadTina}</span>
          </a>
          <button className="mac-menu-row" onClick={resetDesktop}>
            <span>{l.resetDesktop}</span>
          </button>
        </div>
      )}

      {/* Language Menu Dropdown */}
      {langMenuOpen && (
        <div
          className="mac-menu-dropdown"
          style={{ right: 110, maxHeight: 340, overflowY: 'auto' }}
        >
          {localeLinks.map((item) => (
            <a
              key={item.code}
              className="mac-menu-row"
              href={item.href}
              style={{ fontWeight: item.code === locale ? 700 : 400 }}
            >
              <span>{item.label}</span>
              {item.code === locale && <kbd>✓</kbd>}
            </a>
          ))}
        </div>
      )}

      {/* Control Center Popover */}
      {ccOpen && (
        <div className="mac-cc" role="dialog" aria-label={l.controlCenter}>
          <div className="mac-cc-grid">
            <div className="mac-cc-box">
              <button className="mac-cc-toggle" onClick={() => setWifiOn(!wifiOn)}>
                <span className="mac-cc-circle" data-on={wifiOn}>
                  <Wifi size={14} />
                </span>
                <div>
                  <div style={{ fontSize: 12, fontWeight: 600 }}>{l.wifi}</div>
                  <div className="mac-muted" style={{ fontSize: 10.5 }}>
                    {wifiOn ? 'Tina-5G' : 'Off'}
                  </div>
                </div>
              </button>
              <button className="mac-cc-toggle" onClick={() => setBtOn(!btOn)}>
                <span className="mac-cc-circle" data-on={btOn}>
                  <Bluetooth size={14} />
                </span>
                <div>
                  <div style={{ fontSize: 12, fontWeight: 600 }}>{l.bluetooth}</div>
                  <div className="mac-muted" style={{ fontSize: 10.5 }}>
                    {btOn ? 'On' : 'Off'}
                  </div>
                </div>
              </button>
              <button className="mac-cc-toggle">
                <span className="mac-cc-circle" data-on="true">
                  <Share2 size={14} />
                </span>
                <div>
                  <div style={{ fontSize: 12, fontWeight: 600 }}>{l.airdrop}</div>
                  <div className="mac-muted" style={{ fontSize: 10.5 }}>
                    {l.contactsOnly}
                  </div>
                </div>
              </button>
            </div>

            <div style={{ display: 'flex', flexDirection: 'column', gap: 10 }}>
              <button
                className="mac-cc-box"
                style={{
                  flex: 1,
                  display: 'flex',
                  alignItems: 'center',
                  gap: 9,
                  color: 'inherit',
                  cursor: 'pointer',
                  textAlign: 'left',
                }}
                onClick={() => setTheme(theme === 'dark' ? 'light' : 'dark')}
              >
                <span className="mac-cc-circle" data-on={theme === 'dark'}>
                  {theme === 'dark' ? <Moon size={14} /> : <Sun size={14} />}
                </span>
                <div>
                  <div style={{ fontSize: 12, fontWeight: 600 }}>
                    {theme === 'dark' ? l.darkMode : l.lightMode}
                  </div>
                  <div className="mac-muted" style={{ fontSize: 10.5 }}>
                    {theme === 'dark' ? l.sequoiaDark : l.sequoiaLight}
                  </div>
                </div>
              </button>
              <button
                className="mac-cc-box"
                style={{
                  flex: 1,
                  display: 'flex',
                  alignItems: 'center',
                  gap: 9,
                  color: 'inherit',
                  cursor: 'pointer',
                  textAlign: 'left',
                }}
                onClick={() => {
                  setCcOpen(false)
                  setIslandOpen(true)
                }}
              >
                <span className="mac-cc-circle" data-on="true">
                  <Sparkles size={14} />
                </span>
                <div>
                  <div style={{ fontSize: 12, fontWeight: 600 }}>Dynamic Island</div>
                  <div className="mac-muted" style={{ fontSize: 10.5 }}>
                    {l.aiAgents}
                  </div>
                </div>
              </button>
            </div>
          </div>

          <div className="mac-cc-box" style={{ marginBottom: 10 }}>
            <div style={{ fontSize: 11.5, fontWeight: 600, display: 'flex', justifyContent: 'space-between' }}>
              <span>{l.display}</span>
              <span className="mac-muted">{brightness}%</span>
            </div>
            <input
              type="range"
              min={30}
              max={100}
              value={brightness}
              onChange={(e) => setBrightness(Number(e.target.value))}
              className="mac-cc-slider"
            />
          </div>

          <div className="mac-cc-box">
            <div style={{ fontSize: 11.5, fontWeight: 600, display: 'flex', justifyContent: 'space-between' }}>
              <span style={{ display: 'inline-flex', alignItems: 'center', gap: 5 }}>
                <Volume2 size={12} /> {l.sound}
              </span>
              <span className="mac-muted">{masterSound}%</span>
            </div>
            <input
              type="range"
              min={0}
              max={100}
              value={masterSound}
              onChange={(e) => setMasterSound(Number(e.target.value))}
              className="mac-cc-slider"
            />
          </div>
        </div>
      )}

      {/* Hardware MacBook Notch & Dynamic Island */}
      {islandEnabled && (
        <DynamicIsland
          l={l}
          open={islandOpen}
          tab={islandTab}
          setOpen={(v) => {
            if (v) closeAllOverlays()
            setIslandOpen(v)
          }}
          setTab={setIslandTab}
          onOpenSettings={() => openSettings('island')}
          agentElapsed={agentElapsed}
          timerSeconds={timerSeconds}
          timerRunning={timerRunning}
          onTimerToggle={() => setTimerRunning((r) => !r)}
          onTimerPreset={(sec) => {
            setTimerRunning(false)
            setTimerSeconds(sec)
          }}
          onTimerReset={() => {
            setTimerRunning(false)
            setTimerSeconds(300)
          }}
          musicPlaying={musicPlaying}
          onMusicToggle={() => setMusicPlaying((p) => !p)}
          channels={channels}
          onChannelChange={updateChannel}
        />
      )}

      {/* Tina Menu Bar Popover */}
      {popoverOpen && (
        <MenuBarPopover
          l={l}
          locale={locale}
          icon={icon}
          tinaTheme={effectiveTinaTheme}
          tab={popoverTab}
          setTab={setPopoverTab}
          panelTabsEnabled={panelTabsEnabled}
          awakeDuration={awakeDuration}
          setAwakeDuration={setAwakeDuration}
          lidClosed={lidClosed}
          setLidClosed={setLidClosed}
          channels={channels}
          onChannelChange={updateChannel}
          totpItems={totpItems}
          totpRemaining={totpRemaining}
          onCopyTOTP={copyTOTP}
          menuIconsVisible={menuIconsVisible}
          setMenuIconsVisible={setMenuIconsVisible}
          captionsOn={captionsOn}
          setCaptionsOn={setCaptionsOn}
          onOpenSettings={openSettings}
          onOpenWindowGroups={() => openWindow('groups')}
          onClose={() => setPopoverOpen(false)}
        />
      )}

      {/* Right-aligned macOS Desktop Icons */}
      <div className="mac-desktop-icons">
        <button
          className="mac-desk-icon"
          data-selected={selectedIcon === 'settings'}
          onClick={() => setSelectedIcon('settings')}
          onDoubleClick={() => openSettings('general')}
        >
          <span className="mac-desk-glyph settings">
            <Settings size={30} color="#fff" />
          </span>
          <span className="mac-desk-label">{l.tinaSettings}</span>
        </button>

        <button
          className="mac-desk-icon"
          data-selected={selectedIcon === 'totp'}
          onClick={() => setSelectedIcon('totp')}
          onDoubleClick={() => openSettings('totp')}
        >
          <span className="mac-desk-glyph totp">
            <KeyRound size={28} color="#fff" />
          </span>
          <span className="mac-desk-label">{l.totp}</span>
        </button>

        <a
          className="mac-desk-icon"
          href={downloadURL}
          data-selected={selectedIcon === 'download'}
          onClick={() => setSelectedIcon('download')}
        >
          <span className="mac-desk-glyph download">
            <Download size={28} color="#fff" />
          </span>
          <span className="mac-desk-label">{l.downloadTina}</span>
        </a>

        <a
          className="mac-desk-icon"
          href={repo}
          target="_blank"
          rel="noreferrer"
          data-selected={selectedIcon === 'github'}
          onClick={() => setSelectedIcon('github')}
        >
          <span className="mac-desk-glyph github">
            <svg width="28" height="28" viewBox="0 0 24 24" fill="#fff" aria-hidden="true">
              <path d="M12 .7a11.6 11.6 0 0 0-3.67 22.6c.58.1.79-.25.79-.56v-2.12c-3.2.7-3.88-1.36-3.88-1.36-.52-1.34-1.28-1.69-1.28-1.69-1.05-.72.08-.7.08-.7 1.16.08 1.76 1.19 1.76 1.19 1.04 1.77 2.71 1.26 3.37.96.1-.75.41-1.26.74-1.55-2.56-.29-5.25-1.28-5.25-5.71 0-1.26.45-2.29 1.19-3.1-.12-.29-.52-1.46.11-3.05 0 0 .97-.31 3.18 1.18a11.1 11.1 0 0 1 5.78 0c2.21-1.49 3.18-1.18 3.18-1.18.63 1.59.23 2.76.11 3.05.74.81 1.19 1.84 1.19 3.1 0 4.44-2.7 5.41-5.27 5.7.42.36.79 1.06.79 2.15v3.13c0 .31.21.67.8.56A11.6 11.6 0 0 0 12 .7Z" />
            </svg>
          </span>
          <span className="mac-desk-label">{l.github}</span>
        </a>
      </div>

      {/* Draggable macOS Windows */}
      {openWindows.map((id, idx) => {
        if (id === 'settings') {
          return (
            <div
              key={id}
              className="mac-window tina-surface"
              data-tina-theme={effectiveTinaTheme}
              data-max={settingsMax}
              role="dialog"
              aria-label={l.tinaSettings}
              style={{
                left: settingsPos.x,
                top: settingsPos.y,
                width: 'min(920px, calc(100vw - 24px))',
                height: 'min(620px, calc(100dvh - 116px))',
                zIndex: 300 + idx,
              }}
              onPointerDownCapture={() => openWindow('settings')}
            >
              <SettingsWindow
                l={l}
                locale={locale}
                base={base}
                icon={icon}
                downloadURL={downloadURL}
                version={version}
                localeLinks={localeLinks}
                page={settingsSection}
                setPage={setSettingsSection}
                tinaAppearance={tinaAppearance}
                setTinaAppearance={setTinaAppearance}
                launchAtLogin={launchAtLogin}
                setLaunchAtLogin={setLaunchAtLogin}
                keepAwakeHotkeyOn={keepAwakeHotkeyOn}
                setKeepAwakeHotkeyOn={setKeepAwakeHotkeyOn}
                monitorMetrics={monitorMetrics}
                setMonitorMetrics={setMonitorMetrics}
                monitorStyle={monitorStyle}
                setMonitorStyle={setMonitorStyle}
                panelTabsEnabled={panelTabsEnabled}
                setPanelTabsEnabled={setPanelTabsEnabled}
                menuBarIconChoice={menuBarIconChoice}
                setMenuBarIconChoice={setMenuBarIconChoice}
                islandEnabled={islandEnabled}
                setIslandEnabled={setIslandEnabled}
                islandSize={islandSize}
                setIslandSize={setIslandSize}
                islandGlass={islandGlass}
                setIslandGlass={setIslandGlass}
                features={features}
                presets={presets}
                installed={installed}
                setInstalled={setInstalled}
                articles={articles}
                changelog={changelog}
                totpItems={totpItems}
                totpRemaining={totpRemaining}
                onCopyTOTP={copyTOTP}
                onImportSampleTOTP={importSampleTOTP}
                onExportTOTP={exportTOTP}
                channels={channels}
                onChannelChange={updateChannel}
                menuIconsVisible={menuIconsVisible}
                setMenuIconsVisible={setMenuIconsVisible}
                captionsOn={captionsOn}
                setCaptionsOn={setCaptionsOn}
                brightness={brightness}
                setBrightness={setBrightness}
                warmth={warmth}
                setWarmth={setWarmth}
                onOpenIsland={() => {
                  closeAllOverlays()
                  setIslandOpen(true)
                }}
                onShowHud={showHud}
                onClose={() => closeWindow('settings')}
                isMax={settingsMax}
                onToggleMax={() => setSettingsMax((m) => !m)}
                onStartDrag={(e) => {
                  if (settingsMax || (e.target as Element).closest('button, a')) return
                  e.currentTarget.setPointerCapture(e.pointerId)
                  settingsDragRef.current = {
                    ox: e.clientX - settingsPos.x,
                    oy: e.clientY - settingsPos.y,
                  }
                }}
                onDragMove={(e) => {
                  if (!settingsDragRef.current) return
                  const nx = Math.max(
                    8,
                    Math.min(window.innerWidth - 240, e.clientX - settingsDragRef.current.ox),
                  )
                  const ny = Math.max(
                    32,
                    Math.min(window.innerHeight - 120, e.clientY - settingsDragRef.current.oy),
                  )
                  setSettingsPos({ x: nx, y: ny })
                }}
                onDragEnd={() => {
                  settingsDragRef.current = null
                }}
              />
            </div>
          )
        }
        return (
          <DraggableWindow
            key={id}
            title={l.windowGroups}
            initialPos={{ x: 110, y: 92 }}
            size={{ w: 460, h: 310 }}
            zIndex={300 + idx}
            onFocus={() => openWindow('groups')}
            onClose={() => closeWindow('groups')}
          >
            <div style={{ padding: 18 }}>
              <div style={{ fontWeight: 650, fontSize: 15, marginBottom: 6 }}>{l.windowGroups}</div>
              <div className="mac-muted" style={{ marginBottom: 14 }}>
                Group related windows across apps and raise them together with one shortcut.
              </div>
              <div className="mac-form-group" style={{ marginTop: 0 }}>
                <div style={{ fontWeight: 600, marginBottom: 6 }}>Workspace · Coding</div>
                <div className="mac-muted" style={{ marginBottom: 10 }}>
                  Editor · Terminal · Tina Docs
                </div>
                <button
                  className="mac-btn primary"
                  onClick={() => showHud('Raised Coding window group (3 windows)')}
                >
                  {l.raise}
                </button>
              </div>
            </div>
          </DraggableWindow>
        )
      })}

      {/* Floating Live Captions Overlay */}
      {captionsOn && (
        <div className="mac-captions-float" role="region" aria-label={l.liveCaptions}>
          <div style={{ display: 'flex', justifyContent: 'space-between', marginBottom: 6 }}>
            <span style={{ fontSize: 11, fontWeight: 650, color: '#60a5fa' }}>
              ● {l.liveCaptions}
            </span>
            <button
              className="mac-island-close"
              onClick={() => setCaptionsOn(false)}
              aria-label={l.close}
            >
              ×
            </button>
          </div>
          <div style={{ fontSize: 14, fontWeight: 500 }}>{captionLines[captionIndex].en}</div>
          <div style={{ fontSize: 13, color: 'rgba(255,255,255,0.72)', marginTop: 4 }}>
            {captionLines[captionIndex].zh}
          </div>
        </div>
      )}

      {/* Subtle Onboarding Hint */}
      <div className="mac-hint-pill">{l.dragHint}</div>

      {/* macOS HUD Toast */}
      {hud && (
        <div className="mac-hud" role="status">
          <CheckCircle2 size={15} color="#34d399" />
          <span>{hud}</span>
        </div>
      )}

      {/* Bottom macOS 15 Frosted Glass Dock */}
      <div className="mac-dock-wrap">
        <nav className="mac-dock" aria-label="Dock">
          <button
            className="mac-dock-item"
            data-running={popoverOpen}
            style={{ background: 'linear-gradient(180deg, #1f2937, #111827)' }}
            aria-label="Tina"
            onClick={() => {
              const next = !popoverOpen
              closeAllOverlays()
              setPopoverOpen(next)
            }}
          >
            <img src={icon} alt="" style={{ width: 32, height: 32, borderRadius: 8 }} />
            <span className="mac-dock-tooltip">Tina</span>
          </button>

          <button
            className="mac-dock-item"
            data-running={openWindows.includes('settings')}
            style={{ background: 'linear-gradient(180deg, #8e96a6, #59606e)' }}
            aria-label={l.tinaSettings}
            onClick={() => openSettings('general')}
          >
            <Settings size={24} />
            <span className="mac-dock-tooltip">{l.tinaSettings}</span>
          </button>

          <button
            className="mac-dock-item"
            data-running={islandOpen}
            style={{ background: 'linear-gradient(180deg, #18181b, #000000)' }}
            aria-label="Dynamic Island"
            onClick={() => {
              const next = !islandOpen
              closeAllOverlays()
              setIslandOpen(next)
            }}
          >
            <Sparkles size={22} color="#fb923c" />
            <span className="mac-dock-tooltip">Dynamic Island</span>
          </button>

          <button
            className="mac-dock-item"
            data-running={openWindows.includes('settings') && settingsSection === 'totp'}
            style={{ background: 'linear-gradient(180deg, #34d399, #059669)' }}
            aria-label={l.totp}
            onClick={() => openSettings('totp')}
          >
            <KeyRound size={22} />
            <span className="mac-dock-tooltip">{l.totp}</span>
          </button>

          <button
            className="mac-dock-item"
            data-running={captionsOn}
            style={{ background: 'linear-gradient(180deg, #818cf8, #4f46e5)' }}
            aria-label={l.liveCaptions}
            onClick={() => setCaptionsOn(!captionsOn)}
          >
            <Captions size={22} />
            <span className="mac-dock-tooltip">{l.liveCaptions}</span>
          </button>

          <button
            className="mac-dock-item"
            data-running={openWindows.includes('groups')}
            style={{ background: 'linear-gradient(180deg, #f472b6, #db2777)' }}
            aria-label={l.windowGroups}
            onClick={() => openWindow('groups')}
          >
            <AppWindow size={22} />
            <span className="mac-dock-tooltip">{l.windowGroups}</span>
          </button>

          <span className="mac-dock-sep" aria-hidden="true" />

          <a
            className="mac-dock-item"
            href={downloadURL}
            style={{ background: 'linear-gradient(180deg, #38bdf8, #2563eb)' }}
            aria-label={l.downloadTina}
          >
            <Download size={22} />
            <span className="mac-dock-tooltip">{l.downloadTina}</span>
          </a>

          <a
            className="mac-dock-item"
            href={repo}
            target="_blank"
            rel="noreferrer"
            style={{ background: 'linear-gradient(180deg, #333945, #161922)' }}
            aria-label={l.github}
          >
            <svg width="22" height="22" viewBox="0 0 24 24" fill="currentColor" aria-hidden="true">
              <path d="M12 .7a11.6 11.6 0 0 0-3.67 22.6c.58.1.79-.25.79-.56v-2.12c-3.2.7-3.88-1.36-3.88-1.36-.52-1.34-1.28-1.69-1.28-1.69-1.05-.72.08-.7.08-.7 1.16.08 1.76 1.19 1.76 1.19 1.04 1.77 2.71 1.26 3.37.96.1-.75.41-1.26.74-1.55-2.56-.29-5.25-1.28-5.25-5.71 0-1.26.45-2.29 1.19-3.1-.12-.29-.52-1.46.11-3.05 0 0 .97-.31 3.18 1.18a11.1 11.1 0 0 1 5.78 0c2.21-1.49 3.18-1.18 3.18-1.18.63 1.59.23 2.76.11 3.05.74.81 1.19 1.84 1.19 3.1 0 4.44-2.7 5.41-5.27 5.7.42.36.79 1.06.79 2.15v3.13c0 .31.21.67.8.56A11.6 11.6 0 0 0 12 .7Z" />
            </svg>
            <span className="mac-dock-tooltip">{l.github}</span>
          </a>
        </nav>
      </div>
    </div>
  )
}
