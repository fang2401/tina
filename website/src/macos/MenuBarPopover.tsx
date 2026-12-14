import { useState } from 'react'
import {
  Moon,
  Activity,
  Volume2,
  VolumeX,
  KeyRound,
  PanelTop,
  Wrench,
  Settings,
  Power,
  Copy,
  Captions,
  AppWindow,
  Clock,
  ChevronRight,
  ChevronDown,
} from 'lucide-react'
import type { MacCopy } from './i18n'
import type { MixerChannel } from './DynamicIsland'
import type { SettingsPageId } from './SettingsWindow'

export type PopoverTab = 'awake' | 'captions' | 'mixer' | 'monitor' | 'totp' | 'organizer' | 'tools'

export interface TOTPItem {
  id: string
  name: string
  issuer: string
  secret: string
  code: string
  shortcut?: string
}

interface Props {
  l: MacCopy
  locale: string
  icon: string
  tinaTheme: 'light' | 'dark'
  tab: PopoverTab
  setTab: (t: PopoverTab) => void
  panelTabsEnabled: Record<string, boolean>
  awakeDuration: string | null
  setAwakeDuration: (d: string | null) => void
  lidClosed: boolean
  setLidClosed: (v: boolean) => void
  channels: MixerChannel[]
  onChannelChange: (id: string, patch: Partial<MixerChannel>) => void
  totpItems: TOTPItem[]
  totpRemaining: number
  onCopyTOTP: (item: TOTPItem) => void
  menuIconsVisible: boolean
  setMenuIconsVisible: (v: boolean) => void
  captionsOn: boolean
  setCaptionsOn: (v: boolean) => void
  onOpenSettings: (section?: SettingsPageId) => void
  onOpenWindowGroups: () => void
  onClose: () => void
}

export default function MenuBarPopover({
  l,
  locale,
  icon,
  tinaTheme,
  tab,
  setTab,
  panelTabsEnabled,
  awakeDuration,
  setAwakeDuration,
  lidClosed,
  setLidClosed,
  channels,
  onChannelChange,
  totpItems,
  totpRemaining,
  onCopyTOTP,
  menuIconsVisible,
  setMenuIconsVisible,
  captionsOn,
  setCaptionsOn,
  onOpenSettings,
  onOpenWindowGroups,
  onClose,
}: Props) {
  const isZh = locale.startsWith('zh')
  const [hoveredTOTP, setHoveredTOTP] = useState<string | null>(null)
  const [optionsOpen, setOptionsOpen] = useState(false)
  const [allowDisplaySleep, setAllowDisplaySleep] = useState(false)

  const allTabs: { id: PopoverTab; icon: typeof Moon; label: string }[] = [
    { id: 'awake', icon: Moon, label: l.keepAwake },
    { id: 'captions', icon: Captions, label: l.liveCaptions },
    { id: 'mixer', icon: Volume2, label: l.volumeMixer },
    { id: 'monitor', icon: Activity, label: l.systemMonitor },
    { id: 'totp', icon: KeyRound, label: l.totp },
    { id: 'organizer', icon: PanelTop, label: l.organizer },
    { id: 'tools', icon: Wrench, label: l.utilities },
  ]
  const visibleTabs = allTabs.filter((t) => panelTabsEnabled[t.id] !== false)

  const durations = isZh
    ? ['15分钟', '30分钟', '1小时', '2小时', '4小时', '8小时', '∞', '直到...']
    : ['15m', '30m', '1h', '2h', '4h', '8h', '∞', 'Until...']

  return (
    <div
      className="mac-popover tina-surface"
      data-tina-theme={tinaTheme}
      role="dialog"
      aria-label="Tina Panel"
    >
      {/* Centered Tina Icon — matches real-tina-panel.png */}
      <div className="tina-pop-logo">
        <img src={icon} alt="Tina" />
      </div>

      {/* Rounded Pill Icon Tab Strip */}
      <div className="tina-pop-tabs" role="tablist">
        {visibleTabs.map((item) => {
          const Icon = item.icon
          return (
            <button
              key={item.id}
              role="tab"
              aria-selected={tab === item.id}
              aria-label={item.label}
              title={item.label}
              className="tina-pop-tab"
              onClick={() => setTab(item.id)}
            >
              <Icon size={15} />
            </button>
          )
        })}
      </div>

      {/* Keep Awake — 1:1 with real-tina-panel.png */}
      {tab === 'awake' && (
        <>
          <div className="tina-pop-section">{l.keepAwake}</div>
          <div className="tina-pop-card">
            <div className="tina-row">
              <span className="tina-row-title" style={{ fontWeight: 500 }}>
                {awakeDuration ? `${l.keepAwakeOn} (${awakeDuration})` : l.keepAwakeOff}
              </span>
              <button
                role="switch"
                aria-checked={Boolean(awakeDuration)}
                className="tina-toggle"
                onClick={() => setAwakeDuration(awakeDuration ? null : isZh ? '1小时' : '1h')}
              />
            </div>

            <div className="tina-pop-chips">
              {durations.map((d) => {
                const isUntil = d.includes('...')
                return (
                  <button
                    key={d}
                    className="tina-pop-chip"
                    aria-pressed={awakeDuration === d}
                    onClick={() => setAwakeDuration(awakeDuration === d ? null : d)}
                  >
                    {isUntil && <Clock size={11} />}
                    <span>{d}</span>
                  </button>
                )
              })}
            </div>

            <div className="tina-row-sub" style={{ marginTop: 9 }}>
              {l.keepAwakeDesc}
            </div>

            <button
              className="tina-disclosure-btn"
              onClick={() => setOptionsOpen((v) => !v)}
            >
              {optionsOpen ? <ChevronDown size={12} /> : <ChevronRight size={12} />}
              <span>{isZh ? '选项' : 'Options'}</span>
            </button>

            {optionsOpen && (
              <div className="tina-row" style={{ marginTop: 6 }}>
                <span className="tina-row-sub">
                  {isZh ? '允许显示器单独休眠' : 'Allow display to sleep'}
                </span>
                <button
                  role="switch"
                  aria-checked={allowDisplaySleep}
                  className="tina-toggle"
                  onClick={() => setAllowDisplaySleep(!allowDisplaySleep)}
                />
              </div>
            )}

            <div className="tina-divider" style={{ margin: '10px 0' }} />

            <div className="tina-row">
              <div>
                <div className="tina-row-title">{l.keepAwakeLid}</div>
                <div className="tina-row-sub">{l.keepAwakeLidDesc}</div>
              </div>
              <button
                role="switch"
                aria-checked={lidClosed}
                className="tina-toggle"
                onClick={() => setLidClosed(!lidClosed)}
              />
            </div>
          </div>
        </>
      )}

      {tab === 'captions' && (
        <>
          <div className="tina-pop-section">{l.liveCaptions}</div>
          <div className="tina-pop-card">
            <div className="tina-row">
              <div>
                <div className="tina-row-title">{l.captionsOverlay}</div>
                <div className="tina-row-sub">
                  {isZh ? '设备端离线识别系统音频' : 'On-device live system audio captions'}
                </div>
              </div>
              <button
                role="switch"
                aria-checked={captionsOn}
                className="tina-toggle"
                onClick={() => setCaptionsOn(!captionsOn)}
              />
            </div>
          </div>
        </>
      )}

      {tab === 'monitor' && (
        <>
          <div className="tina-pop-section">{l.systemMonitor}</div>
          <div className="tina-pop-card">
            {[
              { name: 'CPU', val: '21%', w: '21%', color: '#38bdf8' },
              { name: 'GPU', val: '14%', w: '14%', color: '#34d399' },
              { name: 'RAM', val: '11.4 / 24 GB', w: '48%', color: '#fbbf24' },
              { name: 'DSK', val: '78%', w: '78%', color: '#ef4444' },
            ].map((m) => (
              <div key={m.name} style={{ marginBottom: 9 }}>
                <div style={{ display: 'flex', justifyContent: 'space-between', fontSize: 11.5, marginBottom: 4 }}>
                  <span>{m.name}</span>
                  <strong>{m.val}</strong>
                </div>
                <div className="tina-progress-bar" style={{ marginTop: 0 }}>
                  <div style={{ width: m.w, background: m.color }} />
                </div>
              </div>
            ))}
          </div>
        </>
      )}

      {tab === 'mixer' && (
        <>
          <div className="tina-pop-section">{l.volumeMixer}</div>
          <div className="tina-pop-card">
            {channels.map((ch) => (
              <div
                key={ch.id}
                style={{
                  display: 'grid',
                  gridTemplateColumns: '74px 1fr 38px 24px',
                  alignItems: 'center',
                  gap: 7,
                  marginBottom: 8,
                }}
              >
                <span style={{ fontSize: 12 }}>{ch.name}</span>
                <input
                  type="range"
                  min={0}
                  max={200}
                  value={ch.muted ? 0 : ch.level}
                  onChange={(e) =>
                    onChannelChange(ch.id, { level: Number(e.target.value), muted: false })
                  }
                  style={{ width: '100%', accentColor: '#2563eb' }}
                />
                <span style={{ fontFamily: 'var(--mac-mono)', fontSize: 11, textAlign: 'right' }}>
                  {ch.muted ? '0%' : `${ch.level}%`}
                </span>
                <button
                  className="tina-tb-btn"
                  aria-label={l.mute}
                  onClick={() => onChannelChange(ch.id, { muted: !ch.muted })}
                >
                  {ch.muted ? <VolumeX size={12} /> : <Volume2 size={12} />}
                </button>
              </div>
            ))}
          </div>
        </>
      )}

      {tab === 'totp' && (
        <>
          <div className="tina-pop-section">
            {l.totp} · {totpRemaining}s
          </div>
          <div className="tina-pop-card">
            {totpItems.map((item, idx) => {
              const revealed = hoveredTOTP === item.id
              return (
                <div key={item.id}>
                  {idx > 0 && <div className="tina-divider" />}
                  <div
                    className="mac-totp-row"
                    style={{ marginBottom: 0, background: 'transparent', border: 0 }}
                    onMouseEnter={() => setHoveredTOTP(item.id)}
                    onMouseLeave={() => setHoveredTOTP(null)}
                    onClick={() => onCopyTOTP(item)}
                  >
                    <div>
                      <div className="tina-row-title">{item.name}</div>
                      {item.shortcut && <span className="mac-kbd-pill">{item.shortcut}</span>}
                    </div>
                    <div style={{ display: 'flex', alignItems: 'center', gap: 8 }}>
                      <span className="mac-totp-code">
                        {revealed ? `${item.code.slice(0, 3)} ${item.code.slice(3)}` : '••• •••'}
                      </span>
                      <Copy size={13} opacity={0.65} />
                    </div>
                  </div>
                </div>
              )
            })}
          </div>
        </>
      )}

      {tab === 'organizer' && (
        <>
          <div className="tina-pop-section">{l.organizer}</div>
          <div className="tina-pop-card">
            <div className="tina-row">
              <div>
                <div className="tina-row-title">{menuIconsVisible ? l.visible : l.hidden}</div>
                <div className="tina-row-sub">{l.clickToToggle}</div>
              </div>
              <button
                role="switch"
                aria-checked={menuIconsVisible}
                className="tina-toggle"
                onClick={() => setMenuIconsVisible(!menuIconsVisible)}
              />
            </div>
          </div>
        </>
      )}

      {tab === 'tools' && (
        <>
          <div className="tina-pop-section">{l.utilities}</div>
          <div className="tina-pop-card">
            <div className="tina-row" style={{ marginBottom: 10 }}>
              <span style={{ display: 'inline-flex', alignItems: 'center', gap: 7, fontSize: 12.5 }}>
                <Captions size={14} /> {l.captionsOverlay}
              </span>
              <button
                role="switch"
                aria-checked={captionsOn}
                className="tina-toggle"
                onClick={() => setCaptionsOn(!captionsOn)}
              />
            </div>
            <button
              className="tina-native-btn"
              style={{ width: '100%' }}
              onClick={() => {
                onClose()
                onOpenWindowGroups()
              }}
            >
              <AppWindow size={14} /> {l.windowGroups}
            </button>
          </div>
        </>
      )}

      {/* Bottom Footer: Settings | Quit — 1:1 with real-tina-panel.png */}
      <div className="tina-pop-footer">
        <button
          className="tina-pop-footer-btn"
          onClick={() => {
            onClose()
            onOpenSettings('general')
          }}
        >
          <Settings size={13} /> {l.settings}
        </button>
        <button className="tina-pop-footer-btn" onClick={onClose}>
          <Power size={13} /> {l.quit}
        </button>
      </div>
    </div>
  )
}
