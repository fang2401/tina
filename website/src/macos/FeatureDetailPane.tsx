import { useState } from 'react'
import {
  ShieldCheck,
  ExternalLink,
  Trash2,
  Play,
  Copy,
  Sparkles,
  Check,
  Terminal,
  Sun,
  BatteryCharging,
  Volume2,
  Palette,
  Scissors,
  Link2,
  FileText,
  Monitor,
  Keyboard,
} from 'lucide-react'
import type { MacCopy } from './i18n'
import type { CatalogFeature } from './SettingsWindow'
import { FEATURE_SCHEMAS, type ControlSpec } from './featureSchemas'

interface Props {
  feature: CatalogFeature
  l: MacCopy
  locale: string
  base: string
  enabled: boolean
  onToggleEnabled: () => void
  onUninstall: () => void
  onShowHud: (msg: string) => void
  onOpenIsland: () => void
  onOpenMonitor: () => void
  brightness: number
  setBrightness: (v: number) => void
  warmth: number
  setWarmth: (v: number) => void
}

export default function FeatureDetailPane({
  feature,
  l,
  locale,
  base,
  enabled,
  onToggleEnabled,
  onUninstall,
  onShowHud,
  onOpenIsland,
  onOpenMonitor,
  brightness,
  setBrightness,
  warmth,
  setWarmth,
}: Props) {
  const isZh = locale.startsWith('zh')

  // Persistent interactive values for per-feature schema controls
  const [controlValues, setControlValues] = useState<Record<string, boolean | number | string>>({})
  const [chargeLimit, setChargeLimit] = useState(80)
  const [snippetInput, setSnippetInput] = useState(';mail')
  const [urlInput, setUrlInput] = useState(
    'https://example.com/mac?utm_source=twitter&utm_medium=social&fbclid=abc123&ref=share',
  )
  const [scratchText, setScratchText] = useState(
    isZh
      ? '# 临时草稿\n- Tina 草稿板支持随时呼出、自动保存\n- 支持 Markdown 列表与代码片段'
      : '# Quick Scratchpad\n- Instant local notes from the menu bar\n- Auto-saved privately on your Mac',
  )
  const [ports, setPorts] = useState([
    { port: 3000, proc: 'node', pid: 41820 },
    { port: 4321, proc: 'astro', pid: 53358 },
    { port: 5432, proc: 'postgres', pid: 12041 },
  ])
  const [procs, setProcs] = useState([
    { name: 'Xcode', mem: '4.2 GB', cpu: '18%' },
    { name: 'Docker', mem: '2.8 GB', cpu: '9%' },
    { name: 'Chrome Helper', mem: '1.4 GB', cpu: '6%' },
  ])
  const [hostsProfile, setHostsProfile] = useState<'default' | 'dev' | 'staging'>('dev')
  const [pickedColor, setPickedColor] = useState('#0A84FF')
  const [cleanerScanned, setCleanerScanned] = useState(false)
  const [windowZone, setWindowZone] = useState<'left' | 'right' | 'center' | 'full'>('left')
  const [audioOut, setAudioOut] = useState('AirPods Pro')
  const [micMuted, setMicMuted] = useState(false)
  const [clipItems] = useState([
    'brew install --cask tina',
    'https://github.com/zbl-jerry/tina',
    'defaults write com.apple.dock autohide-delay -float 0',
  ])

  const cleanedUrl = (() => {
    try {
      const u = new URL(urlInput)
      for (const k of [...u.searchParams.keys()]) {
        if (/^(utm_|fbclid|gclid|ref|spm|igshid)/i.test(k)) u.searchParams.delete(k)
      }
      return u.toString()
    } catch {
      return urlInput
    }
  })()

  const expandedSnippet = snippetInput
    .replace(/;mail/g, 'jerry@tina.app')
    .replace(/;date/g, new Date().toISOString().slice(0, 10))
    .replace(/;shrug/g, '¯\\_(ツ)_/¯')

  const renderInteractiveDemo = () => {
    const id = feature.id

    // 1. Live Desktop Display & Energy controls
    if (id === 'nightWarmth') {
      return (
        <div className="tina-card">
          <div className="tina-card-heading">
            <Sun size={14} style={{ verticalAlign: -2, marginRight: 6 }} />
            {isZh ? '实时色温预览（拖动直接作用于当前桌面）' : 'Live Warmth Tint (applies to desktop)'}
          </div>
          <div className="tina-row" style={{ marginBottom: 8 }}>
            <span className="tina-row-sub">{isZh ? '暖色强度' : 'Warmth Intensity'}</span>
            <strong>{warmth}%</strong>
          </div>
          <input
            type="range"
            min={0}
            max={80}
            value={warmth}
            onChange={(e) => setWarmth(Number(e.target.value))}
            style={{ width: '100%', accentColor: '#f59e0b' }}
          />
        </div>
      )
    }

    if (id === 'brightness' || id === 'extraBrightness') {
      return (
        <div className="tina-card">
          <div className="tina-card-heading">
            <Monitor size={14} style={{ verticalAlign: -2, marginRight: 6 }} />
            {isZh ? '实时显示器亮度调节' : 'Live Display Brightness'}
          </div>
          <div className="tina-row" style={{ marginBottom: 8 }}>
            <span className="tina-row-sub">{isZh ? '当前亮度' : 'Current Brightness'}</span>
            <strong>{brightness}%</strong>
          </div>
          <input
            type="range"
            min={30}
            max={100}
            value={brightness}
            onChange={(e) => setBrightness(Number(e.target.value))}
            style={{ width: '100%', accentColor: '#0a84ff' }}
          />
        </div>
      )
    }

    if (id === 'chargeLimit') {
      return (
        <div className="tina-card">
          <div className="tina-card-heading">
            <BatteryCharging size={14} style={{ verticalAlign: -2, marginRight: 6 }} />
            {isZh ? '充电上限保护' : 'Battery Charge Limit'}
          </div>
          <div className="tina-row" style={{ marginBottom: 8 }}>
            <span className="tina-row-sub">{isZh ? '上限阈值' : 'Limit Threshold'}</span>
            <strong>{chargeLimit}%</strong>
          </div>
          <input
            type="range"
            min={50}
            max={100}
            step={5}
            value={chargeLimit}
            onChange={(e) => setChargeLimit(Number(e.target.value))}
            style={{ width: '100%', accentColor: '#10b981' }}
          />
          <div className="tina-row-sub" style={{ marginTop: 8 }}>
            {isZh
              ? `达到 ${chargeLimit}% 后自动停止充电，使用电源适配器直供，延长电池寿命。`
              : `Stops charging at ${chargeLimit}% and runs on adapter power to preserve battery health.`}
          </div>
        </div>
      )
    }

    // 2. Utilities: Port Manager, Kill Process, Scratchpad, Hosts, Cleaner, Color Picker
    if (id === 'portManager') {
      return (
        <div className="tina-card">
          <div className="tina-card-heading">
            <Terminal size={14} style={{ verticalAlign: -2, marginRight: 6 }} />
            {isZh ? '本机监听端口（点击可模拟结束进程）' : 'Listening Ports (click to kill demo)'}
          </div>
          {ports.length === 0 ? (
            <div className="tina-row">
              <span className="tina-row-sub">{isZh ? '所有端口已释放' : 'All ports cleared'}</span>
              <button
                className="tina-native-btn"
                onClick={() =>
                  setPorts([
                    { port: 3000, proc: 'node', pid: 41820 },
                    { port: 4321, proc: 'astro', pid: 53358 },
                  ])
                }
              >
                {l.reset}
              </button>
            </div>
          ) : (
            ports.map((p, i) => (
              <div key={p.port}>
                {i > 0 && <div className="tina-divider" />}
                <div className="tina-row">
                  <div>
                    <div className="tina-row-title">
                      :{p.port} · {p.proc}
                    </div>
                    <div className="tina-row-sub">PID {p.pid} · 127.0.0.1</div>
                  </div>
                  <button
                    className="tina-native-btn"
                    onClick={() => {
                      setPorts((prev) => prev.filter((x) => x.port !== p.port))
                      onShowHud(`Killed ${p.proc} (:${p.port})`)
                    }}
                  >
                    <Trash2 size={12} /> {isZh ? '结束' : 'Kill'}
                  </button>
                </div>
              </div>
            ))
          )}
        </div>
      )
    }

    if (id === 'killProcess') {
      return (
        <div className="tina-card">
          <div className="tina-card-heading">{isZh ? '高占用进程' : 'Active Processes'}</div>
          {procs.map((p, i) => (
            <div key={p.name}>
              {i > 0 && <div className="tina-divider" />}
              <div className="tina-row">
                <div>
                  <div className="tina-row-title">{p.name}</div>
                  <div className="tina-row-sub">
                    RAM {p.mem} · CPU {p.cpu}
                  </div>
                </div>
                <button
                  className="tina-native-btn"
                  onClick={() => {
                    setProcs((prev) => prev.filter((x) => x.name !== p.name))
                    onShowHud(`${isZh ? '已强制退出' : 'Force quit'} ${p.name}`)
                  }}
                >
                  {isZh ? '退出' : 'Force Quit'}
                </button>
              </div>
            </div>
          ))}
        </div>
      )
    }

    if (id === 'scratchpad') {
      return (
        <div className="tina-card">
          <div className="tina-card-heading">
            <FileText size={14} style={{ verticalAlign: -2, marginRight: 6 }} />
            {isZh ? '实时草稿板体验' : 'Live Scratchpad Editor'}
          </div>
          <textarea
            value={scratchText}
            onChange={(e) => setScratchText(e.target.value)}
            rows={5}
            style={{
              width: '100%',
              padding: 10,
              borderRadius: 8,
              border: '0.5px solid var(--ts-border)',
              background: 'var(--ts-bg)',
              color: 'var(--ts-text)',
              fontFamily: 'var(--mac-mono)',
              fontSize: 12,
              resize: 'vertical',
            }}
          />
        </div>
      )
    }

    if (id === 'hostsProfiles') {
      return (
        <div className="tina-card">
          <div className="tina-card-heading">{isZh ? 'Hosts 方案切换' : 'Hosts Profiles'}</div>
          <div style={{ display: 'flex', gap: 8, marginBottom: 10 }}>
            {(['default', 'dev', 'staging'] as const).map((prof) => (
              <button
                key={prof}
                className={hostsProfile === prof ? 'tina-native-btn primary' : 'tina-native-btn'}
                onClick={() => {
                  setHostsProfile(prof)
                  onShowHud(`Hosts → ${prof}`)
                }}
              >
                {prof}
              </button>
            ))}
          </div>
          <pre
            style={{
              margin: 0,
              padding: 10,
              borderRadius: 8,
              background: 'var(--ts-bg)',
              fontFamily: 'var(--mac-mono)',
              fontSize: 11.5,
              overflowX: 'auto',
            }}
          >
            {hostsProfile === 'default'
              ? '127.0.0.1 localhost'
              : hostsProfile === 'dev'
                ? '127.0.0.1 api.tina.local\n127.0.0.1 web.tina.local'
                : '10.0.4.22 staging.tina.internal'}
          </pre>
        </div>
      )
    }

    if (id === 'colorPicker') {
      return (
        <div className="tina-card">
          <div className="tina-card-heading">
            <Palette size={14} style={{ verticalAlign: -2, marginRight: 6 }} />
            {isZh ? '取色器色板' : 'Color Picker Swatches'}
          </div>
          <div style={{ display: 'flex', gap: 8, alignItems: 'center', flexWrap: 'wrap' }}>
            {['#0A84FF', '#34D399', '#F59E0B', '#EC4899', '#8B5CF6', '#EF4444'].map((hex) => (
              <button
                key={hex}
                onClick={() => {
                  setPickedColor(hex)
                  navigator.clipboard?.writeText(hex).catch(() => {})
                  onShowHud(`${l.copied}: ${hex}`)
                }}
                style={{
                  width: 30,
                  height: 30,
                  borderRadius: 8,
                  border: pickedColor === hex ? '2px solid var(--ts-text)' : '1px solid var(--ts-border)',
                  background: hex,
                  cursor: 'pointer',
                }}
                aria-label={hex}
              />
            ))}
            <span className="tina-shortcut-pill">{pickedColor}</span>
          </div>
        </div>
      )
    }

    if (id === 'cleaner' || id === 'uninstaller') {
      return (
        <div className="tina-card">
          <div className="tina-row">
            <div>
              <div className="tina-row-title">
                {cleanerScanned
                  ? isZh
                    ? '发现可清理缓存 2.84 GB'
                    : 'Found 2.84 GB of reclaimable caches'
                  : isZh
                    ? '快速安全扫描'
                    : 'Quick Safe Scan'}
              </div>
              <div className="tina-row-sub">
                {cleanerScanned
                  ? 'Xcode DerivedData (1.9 GB) · Browser Cache (640 MB) · Logs (300 MB)'
                  : isZh
                    ? '移至废纸篓前逐项复核，不误删关键数据。'
                    : 'Review every item before moving to Trash.'}
              </div>
            </div>
            <button
              className="tina-native-btn primary"
              onClick={() => {
                setCleanerScanned(!cleanerScanned)
                onShowHud(
                  cleanerScanned
                    ? isZh
                      ? '已释放 2.84 GB（演示）'
                      : 'Freed 2.84 GB (demo)'
                    : isZh
                      ? '扫描完成：2.84 GB'
                      : 'Scan complete: 2.84 GB',
                )
              }}
            >
              {cleanerScanned ? (isZh ? '移到废纸篓' : 'Move to Trash') : isZh ? '开始扫描' : 'Scan Now'}
            </button>
          </div>
        </div>
      )
    }

    // 3. Files & Clipboard
    if (id === 'urlCleaner') {
      return (
        <div className="tina-card">
          <div className="tina-card-heading">
            <Link2 size={14} style={{ verticalAlign: -2, marginRight: 6 }} />
            {isZh ? '实时追踪参数清理演示' : 'Live URL Tracking Stripper'}
          </div>
          <input
            type="text"
            className="tina-search-field"
            value={urlInput}
            onChange={(e) => setUrlInput(e.target.value)}
          />
          <div className="tina-row" style={{ marginTop: 10 }}>
            <code style={{ fontSize: 11.5, wordBreak: 'break-all', color: '#10b981' }}>
              {cleanedUrl}
            </code>
            <button
              className="tina-native-btn"
              onClick={() => {
                navigator.clipboard?.writeText(cleanedUrl).catch(() => {})
                onShowHud(isZh ? '已复制纯净链接' : 'Copied clean URL')
              }}
            >
              <Copy size={12} />
            </button>
          </div>
        </div>
      )
    }

    if (id === 'clipboardHistory' || id === 'pastePlain') {
      return (
        <div className="tina-card">
          <div className="tina-card-heading">
            <Scissors size={14} style={{ verticalAlign: -2, marginRight: 6 }} />
            {isZh ? '剪贴板历史（点击复制）' : 'Clipboard History (click to copy)'}
          </div>
          {clipItems.map((txt, i) => (
            <div key={txt}>
              {i > 0 && <div className="tina-divider" />}
              <div
                className="tina-row"
                style={{ cursor: 'pointer' }}
                onClick={() => {
                  navigator.clipboard?.writeText(txt).catch(() => {})
                  onShowHud(isZh ? '已复制到剪贴板' : 'Copied to clipboard')
                }}
              >
                <code style={{ fontSize: 11.5 }}>{txt}</code>
                <Copy size={13} opacity={0.6} />
              </div>
            </div>
          ))}
        </div>
      )
    }

    // 4. Text Snippets & Input
    if (id === 'textSnippets') {
      return (
        <div className="tina-card">
          <div className="tina-card-heading">
            <Keyboard size={14} style={{ verticalAlign: -2, marginRight: 6 }} />
            {isZh ? '文本片段实时展开（试试 ;mail / ;date / ;shrug）' : 'Live Snippet Expansion (try ;mail / ;date / ;shrug)'}
          </div>
          <input
            type="text"
            className="tina-search-field"
            value={snippetInput}
            onChange={(e) => setSnippetInput(e.target.value)}
          />
          <div className="tina-row-sub" style={{ marginTop: 8 }}>
            → <strong style={{ color: 'var(--ts-text)' }}>{expandedSnippet}</strong>
          </div>
        </div>
      )
    }

    // 5. Sound features
    if (id === 'soundOutputSwitcher' || id === 'audioPriority') {
      return (
        <div className="tina-card">
          <div className="tina-card-heading">
            <Volume2 size={14} style={{ verticalAlign: -2, marginRight: 6 }} />
            {isZh ? '音频输出设备切换' : 'Audio Output Device'}
          </div>
          {['AirPods Pro', 'MacBook Pro Speakers', 'Studio Display Audio'].map((dev, i) => (
            <div key={dev}>
              {i > 0 && <div className="tina-divider" />}
              <button
                className="tina-row"
                style={{
                  width: '100%',
                  border: 0,
                  background: 'transparent',
                  padding: 0,
                  cursor: 'pointer',
                  textAlign: 'left',
                }}
                onClick={() => {
                  setAudioOut(dev)
                  onShowHud(`${isZh ? '已切换到' : 'Switched to'} ${dev}`)
                }}
              >
                <span className="tina-row-title">{dev}</span>
                {audioOut === dev && <Check size={14} color="var(--ts-accent)" />}
              </button>
            </div>
          ))}
        </div>
      )
    }

    if (id === 'micMute') {
      return (
        <div className="tina-card">
          <div className="tina-row">
            <div>
              <div className="tina-row-title">
                {micMuted ? (isZh ? '麦克风已全局静音' : 'Microphone Muted Globally') : isZh ? '麦克风开启中' : 'Microphone Live'}
              </div>
              <div className="tina-row-sub">⇧⌘M</div>
            </div>
            <button
              className={micMuted ? 'tina-native-btn primary' : 'tina-native-btn'}
              onClick={() => {
                setMicMuted(!micMuted)
                onShowHud(!micMuted ? (isZh ? '麦克风已静音' : 'Mic Muted') : isZh ? '麦克风已恢复' : 'Mic Unmuted')
              }}
            >
              {micMuted ? (isZh ? '取消静音' : 'Unmute') : l.mute}
            </button>
          </div>
        </div>
      )
    }

    // 6. Dynamic Island sub-features -> direct live Notch trigger
    if (feature.groupId === 'dynamicIsland' || id.startsWith('notch')) {
      return (
        <div className="tina-card">
          <div className="tina-row">
            <div>
              <div className="tina-row-title">
                <Sparkles size={14} style={{ verticalAlign: -2, marginRight: 6, color: '#f59e0b' }} />
                {isZh ? '在顶部刘海灵动岛中实时体验' : 'Try live in the top Notch Dynamic Island'}
              </div>
              <div className="tina-row-sub">{feature.description}</div>
            </div>
            <button className="tina-native-btn primary" onClick={onOpenIsland}>
              <Play size={12} /> {l.tryIt}
            </button>
          </div>
        </div>
      )
    }

    // 7. Monitor sub-features -> direct live Menu Bar gauge trigger
    if (feature.groupId === 'monitor' || id.startsWith('monitor')) {
      return (
        <div className="tina-card">
          <div className="tina-row">
            <div>
              <div className="tina-row-title">{isZh ? '实时菜单栏仪表联动' : 'Live Menu Bar Telemetry'}</div>
              <div className="tina-row-sub">
                {isZh
                  ? '在「监视」页可切换数值/条形样式并即时反映到顶部菜单栏。'
                  : 'Switch between Numeric and Bars in Monitor to update the live top menu bar.'}
              </div>
            </div>
            <button className="tina-native-btn primary" onClick={onOpenMonitor}>
              {isZh ? '打开监视预览' : 'Open Monitor'}
            </button>
          </div>
        </div>
      )
    }

    // 8. Window Layout interactive preview (dedicated to windowLayout only)
    if (id === 'windowLayout') {
      return (
        <div className="tina-card">
          <div className="tina-card-heading">{isZh ? '窗口布局实时模拟' : 'Window Layout Preview'}</div>
          <div style={{ display: 'flex', gap: 6, marginBottom: 10, flexWrap: 'wrap' }}>
            {(
              [
                ['left', isZh ? '左半屏 ⌃⌥←' : 'Left Half'],
                ['right', isZh ? '右半屏 ⌃⌥→' : 'Right Half'],
                ['center', isZh ? '居中 ⌃⌥C' : 'Center'],
                ['full', isZh ? '最大化 ⌃⌥↩' : 'Maximize'],
              ] as const
            ).map(([zone, label]) => (
              <button
                key={zone}
                className={windowZone === zone ? 'tina-native-btn primary' : 'tina-native-btn'}
                onClick={() => setWindowZone(zone)}
              >
                {label}
              </button>
            ))}
          </div>
          <div
            style={{
              height: 96,
              borderRadius: 10,
              background: 'var(--ts-bg)',
              border: '0.5px solid var(--ts-border)',
              position: 'relative',
              overflow: 'hidden',
            }}
          >
            <div
              style={{
                position: 'absolute',
                top: windowZone === 'center' ? 14 : 6,
                bottom: windowZone === 'center' ? 14 : 6,
                left: windowZone === 'right' ? '51%' : windowZone === 'center' ? '18%' : 6,
                right: windowZone === 'left' ? '51%' : windowZone === 'center' ? '18%' : 6,
                borderRadius: 7,
                background: 'var(--ts-accent-soft)',
                border: '1.5px solid var(--ts-accent)',
                transition: 'all 0.22s cubic-bezier(0.22,1,0.36,1)',
              }}
            />
          </div>
        </div>
      )
    }

    if (id === 'macSettings') {
      const defaultsRows = [
        ['autohide', 'true'],
        ['orientation', 'bottom'],
        ['mineffect', 'genie'],
        ['AppleShowAllFiles', 'false'],
        ['AppleShowAllExtensions', 'true'],
        ['ShowPathbar', 'true'],
        ['KeyRepeat', '2'],
        ['InitialKeyRepeat', '15'],
        ['location', '~/Desktop'],
        ['type', 'png'],
      ]
      return (
        <div className="tina-card">
          <div className="tina-card-heading">{isZh ? '当前值' : 'Current Values'}</div>
          {defaultsRows.map(([k, v], i) => (
            <div key={k}>
              {i > 0 && <div className="tina-divider" />}
              <div className="tina-row" style={{ padding: '4px 0' }}>
                <span style={{ fontFamily: 'var(--mac-mono)', fontSize: 12 }}>{k}</span>
                <span className="tina-row-sub" style={{ fontFamily: 'var(--mac-mono)' }}>
                  {v}
                </span>
              </div>
            </div>
          ))}
        </div>
      )
    }

    if (id === 'usageStats') {
      return (
        <div className="tina-card">
          <div className="tina-card-heading">{isZh ? '今天' : 'Today'}</div>
          {[
            [isZh ? '屏幕时间' : 'Screen time', '6h 42m'],
            [isZh ? '按键次数' : 'Keystrokes', '4,812'],
            [isZh ? '点击次数' : 'Clicks', '2,190'],
            ['Xcode', '2h 18m'],
            ['Safari', '1h 45m'],
            ['Terminal', '1h 12m'],
          ].map(([k, v], i) => (
            <div key={k}>
              {i > 0 && <div className="tina-divider" />}
              <div className="tina-row" style={{ padding: '4px 0' }}>
                <span className="tina-row-title">{k}</span>
                <span className="tina-row-sub" style={{ fontFamily: 'var(--mac-mono)' }}>
                  {v}
                </span>
              </div>
            </div>
          ))}
        </div>
      )
    }

    return null
  }

  const schema = FEATURE_SCHEMAS[feature.id]
  const renderSchemaControl = (ctrl: ControlSpec) => {
    const stateKey = `${feature.id}:${ctrl.key}`
    const label = isZh ? ctrl.labelZh : ctrl.labelEn
    if (ctrl.type === 'toggle') {
      const checked = (controlValues[stateKey] as boolean | undefined) ?? ctrl.defaultVal
      const sub = isZh ? ctrl.descZh : ctrl.descEn
      return (
        <div className="tina-row">
          <div style={{ paddingRight: 12 }}>
            <div className="tina-row-title">{label}</div>
            {sub && <div className="tina-row-sub">{sub}</div>}
          </div>
          <button
            role="switch"
            aria-checked={checked}
            aria-label={label}
            className="tina-toggle"
            onClick={() => setControlValues((prev) => ({ ...prev, [stateKey]: !checked }))}
          />
        </div>
      )
    }
    if (ctrl.type === 'slider') {
      const val = (controlValues[stateKey] as number | undefined) ?? ctrl.defaultVal
      return (
        <div>
          <div className="tina-row" style={{ marginBottom: 6 }}>
            <span className="tina-row-title">{label}</span>
            <strong style={{ fontFamily: 'var(--mac-mono)', fontSize: 12 }}>
              {val}
              {ctrl.unit}
            </strong>
          </div>
          <input
            type="range"
            min={ctrl.min}
            max={ctrl.max}
            step={ctrl.step}
            value={val}
            aria-label={label}
            onChange={(e) =>
              setControlValues((prev) => ({ ...prev, [stateKey]: Number(e.target.value) }))
            }
            style={{ width: '100%', accentColor: '#0a84ff' }}
          />
        </div>
      )
    }
    if (ctrl.type === 'segment') {
      const val = (controlValues[stateKey] as string | undefined) ?? ctrl.defaultVal
      return (
        <div className="tina-row" style={{ gap: 12, flexWrap: 'wrap' }}>
          <span className="tina-row-title">{label}</span>
          <div className="tina-segmented" style={{ marginTop: 0, width: 'auto' }}>
            {ctrl.options.map((opt) => (
              <button
                key={opt.value}
                aria-pressed={val === opt.value}
                onClick={() => setControlValues((prev) => ({ ...prev, [stateKey]: opt.value }))}
                style={{ padding: '4px 10px' }}
              >
                {isZh ? opt.zh : opt.en}
              </button>
            ))}
          </div>
        </div>
      )
    }
    if (ctrl.type === 'select') {
      const val = (controlValues[stateKey] as string | undefined) ?? ctrl.defaultVal
      return (
        <div className="tina-row">
          <span className="tina-row-title">{label}</span>
          <select
            className="tina-select"
            aria-label={label}
            value={val}
            onChange={(e) => setControlValues((prev) => ({ ...prev, [stateKey]: e.target.value }))}
          >
            {ctrl.options.map((opt) => (
              <option key={opt.value} value={opt.value}>
                {isZh ? opt.zh : opt.en}
              </option>
            ))}
          </select>
        </div>
      )
    }
    if (ctrl.type === 'action') {
      return (
        <div className="tina-row">
          <button
            className="tina-native-btn"
            onClick={() => onShowHud(isZh ? ctrl.hudZh : ctrl.hudEn)}
          >
            {label}
          </button>
        </div>
      )
    }
    return (
      <div className="tina-row">
        <span className="tina-row-title">{label}</span>
        <div style={{ display: 'flex', alignItems: 'center', gap: 6 }}>
          <span className="tina-shortcut-pill">{ctrl.defaultVal}</span>
          <button
            className="tina-native-btn"
            style={{ fontSize: 11, padding: '2px 8px' }}
            onClick={() => onShowHud(isZh ? `已重置 ${label} 快捷键` : `Reset ${label}`)}
          >
            {isZh ? '重置' : 'Reset'}
          </button>
        </div>
      </div>
    )
  }

  const pageTitle = (isZh ? schema?.pageTitleZh : schema?.pageTitleEn) || feature.title
  const pageSubtitle = (isZh ? schema?.subtitleZh : schema?.subtitleEn) || feature.description
  const pageNote = isZh ? schema?.noteZh : schema?.noteEn

  return (
    <div className="tina-pane">
      {/* Header matching real Tina Settings page header */}
      <div className="tina-row" style={{ alignItems: 'flex-start' }}>
        <div>
          <div style={{ display: 'flex', alignItems: 'center', gap: 8 }}>
            <h2 className="tina-pane-title">{pageTitle}</h2>
            {feature.beta && (
              <span className="mac-badge orange">{isZh ? '实验性' : 'Beta'}</span>
            )}
          </div>
          <p className="tina-pane-sub">{pageSubtitle}</p>
        </div>
        {!schema && (
          <div style={{ display: 'flex', alignItems: 'center', gap: 8 }}>
            <button
              role="switch"
              aria-checked={enabled}
              aria-label={feature.title}
              className="tina-toggle"
              onClick={onToggleEnabled}
            />
          </div>
        )}
      </div>

      {/* Authentic Per-Feature Multi-Section Real Configuration Controls */}
      {schema &&
        schema.sections.map((sec) => (
          <div key={sec.titleEn} style={{ display: 'flex', flexDirection: 'column', gap: 6 }}>
            <div className="tina-section-heading" style={{ marginTop: 2, paddingLeft: 4 }}>
              {isZh ? sec.titleZh : sec.titleEn}
            </div>
            <div className="tina-card">
              {sec.controls.map((ctrl, idx) => (
                <div key={ctrl.key}>
                  {idx > 0 && <div className="tina-divider" />}
                  {renderSchemaControl(ctrl)}
                </div>
              ))}
            </div>
          </div>
        ))}

      {/* Specialized live interactive demo widget (when applicable) */}
      {renderInteractiveDemo()}

      {pageNote && (
        <div className="tina-row-sub" style={{ padding: '0 6px', lineHeight: 1.5 }}>
          {pageNote}
        </div>
      )}

      {/* Subtle footer with Permissions & Guide + Remove */}
      <div className="tina-card">
        <div className="tina-row">
          <div className="tina-row-left">
            <span className="tina-badge-icon">
              <ShieldCheck size={14} />
            </span>
            <div>
              <div className="tina-row-title">{isZh ? '所需权限' : 'Required Permissions'}</div>
              <div className="tina-row-sub">
                {feature.permissions.length > 0
                  ? feature.permissions.join(' · ')
                  : isZh
                    ? '无需额外系统权限，纯本地运行。'
                    : 'No extra macOS permissions required. Runs locally.'}
              </div>
            </div>
          </div>
          <div style={{ display: 'flex', gap: 6 }}>
            <a className="tina-native-btn" href={`${base}guide/ref-${feature.id}/`}>
              {l.guide} <ExternalLink size={12} />
            </a>
            <button className="tina-native-btn" onClick={onUninstall}>
              {l.remove}
            </button>
          </div>
        </div>
      </div>
    </div>
  )
}
