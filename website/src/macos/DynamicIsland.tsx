import {
  Sparkles,
  Timer as TimerIcon,
  Settings,
  Volume2,
  Music,
  Play,
  Pause,
  SkipBack,
  SkipForward,
  RotateCcw,
  X,
  VolumeX,
  TrendingUp,
} from 'lucide-react'
import type { MacCopy } from './i18n'

export type IslandTab = 'agents' | 'timer' | 'mixer' | 'music'

export interface MixerChannel {
  id: string
  name: string
  level: number
  muted: boolean
}

interface Props {
  l: MacCopy
  open: boolean
  tab: IslandTab
  setOpen: (v: boolean) => void
  setTab: (t: IslandTab) => void
  onOpenSettings: () => void
  agentElapsed: number
  timerSeconds: number
  timerRunning: boolean
  onTimerToggle: () => void
  onTimerPreset: (seconds: number) => void
  onTimerReset: () => void
  musicPlaying: boolean
  onMusicToggle: () => void
  channels: MixerChannel[]
  onChannelChange: (id: string, patch: Partial<MixerChannel>) => void
}

function fmtMMSS(sec: number) {
  const m = Math.floor(sec / 60)
  const s = sec % 60
  return `${m}:${String(s).padStart(2, '0')}`
}

export default function DynamicIsland({
  l,
  open,
  tab,
  setOpen,
  setTab,
  onOpenSettings,
  agentElapsed,
  timerSeconds,
  timerRunning,
  onTimerToggle,
  onTimerPreset,
  onTimerReset,
  musicPlaying,
  onMusicToggle,
  channels,
  onChannelChange,
}: Props) {
  const headerTitle =
    tab === 'agents'
      ? l.aiAgents
      : tab === 'timer'
        ? l.timer
        : tab === 'mixer'
          ? l.volumeMixer
          : l.nowPlaying

  return (
    <div className="mac-notch-anchor">
      <div className="mac-notch-shell" data-open={open}>
        {!open ? (
          <button
            className="mac-notch-pill"
            onClick={() => setOpen(true)}
            aria-label={l.aiAgents}
            aria-expanded="false"
          >
            <span className="mac-notch-spark">
              <Sparkles size={12} />
              <span className="mac-notch-pulse" />
            </span>
            <span className="mac-notch-time">
              {timerRunning ? fmtMMSS(timerSeconds) : fmtMMSS(agentElapsed)}
            </span>
          </button>
        ) : (
          <div className="mac-island-body" role="dialog" aria-label={headerTitle}>
            <div className="mac-island-header">
              <h3>{headerTitle}</h3>
              <button
                className="mac-island-close"
                onClick={() => setOpen(false)}
                aria-label={l.close}
              >
                <X size={13} />
              </button>
            </div>

            {tab === 'agents' && (
              <>
                <div className="mac-island-grid">
                  <div className="mac-island-card">
                    <div className="mac-island-card-head">
                      <span>✦ Claude</span>
                      <span className="mac-badge orange">Max 5x</span>
                    </div>
                    <div className="mac-meter-row">
                      <div className="mac-meter-meta">
                        <span>{l.session} · 2h 13m</span>
                        <b>63%</b>
                      </div>
                      <div className="mac-meter-track">
                        <div className="mac-meter-fill orange" style={{ width: '63%' }} />
                      </div>
                    </div>
                    <div className="mac-meter-row">
                      <div className="mac-meter-meta">
                        <span>{l.week} · 3d 3h</span>
                        <b>42%</b>
                      </div>
                      <div className="mac-meter-track">
                        <div className="mac-meter-fill green" style={{ width: '42%' }} />
                      </div>
                    </div>
                  </div>

                  <div className="mac-island-card">
                    <div className="mac-island-card-head">
                      <span>&lt;/&gt; Codex</span>
                      <span className="mac-badge blue">Plus</span>
                    </div>
                    <div className="mac-meter-row">
                      <div className="mac-meter-meta">
                        <span>{l.session} · 3h 40m</span>
                        <b>78%</b>
                      </div>
                      <div className="mac-meter-track">
                        <div className="mac-meter-fill blue" style={{ width: '78%' }} />
                      </div>
                    </div>
                    <div className="mac-meter-row">
                      <div className="mac-meter-meta">
                        <span>{l.week} · 5d 1h</span>
                        <b>17%</b>
                      </div>
                      <div className="mac-meter-track">
                        <div className="mac-meter-fill amber" style={{ width: '17%' }} />
                      </div>
                    </div>
                  </div>

                  <div className="mac-island-card">
                    <div className="mac-island-card-head">
                      <span>{l.spending}</span>
                      <span className="mac-muted">{l.today}</span>
                    </div>
                    <div className="mac-spend-value">$14.80</div>
                    <div className="mac-spend-sub">7.4M tokens · 92% cache hit</div>
                  </div>

                  <div className="mac-island-card">
                    <div className="mac-island-card-head">
                      <span>{l.activeNow}</span>
                      <span className="mac-notch-time">{fmtMMSS(agentElapsed)}</span>
                    </div>
                    <div style={{ fontSize: 12, fontWeight: 600 }}>✦ tina-macos</div>
                    <div className="mac-spend-sub">Active session · 4.3K written</div>
                  </div>
                </div>

                <div
                  className="mac-island-card"
                  style={{
                    marginTop: 10,
                    display: 'flex',
                    alignItems: 'center',
                    justifyContent: 'space-between',
                  }}
                >
                  <span style={{ display: 'inline-flex', alignItems: 'center', gap: 6, fontSize: 12 }}>
                    <TrendingUp size={14} color="#60a5fa" />
                    {l.trend}
                  </span>
                  <div style={{ display: 'flex', alignItems: 'flex-end', gap: 4, height: 18 }}>
                    {[28, 42, 35, 68, 54, 88, 72].map((h, i) => (
                      <span
                        key={i}
                        style={{
                          width: 6,
                          height: `${h}%`,
                          borderRadius: 3,
                          background: i === 5 ? '#60a5fa' : 'rgba(255,255,255,0.22)',
                        }}
                      />
                    ))}
                  </div>
                </div>
              </>
            )}

            {tab === 'timer' && (
              <div className="mac-island-card" style={{ textAlign: 'center', padding: '16px 14px' }}>
                <div
                  style={{
                    fontFamily: 'var(--mac-mono)',
                    fontSize: 38,
                    fontWeight: 700,
                    letterSpacing: '-0.02em',
                    marginBottom: 12,
                  }}
                >
                  {fmtMMSS(timerSeconds)}
                </div>
                <div style={{ display: 'flex', justifyContent: 'center', gap: 8, marginBottom: 12 }}>
                  {[60, 300, 900, 1500].map((sec) => (
                    <button
                      key={sec}
                      className="mac-chip"
                      style={{ padding: '0 10px' }}
                      aria-pressed={timerSeconds === sec && !timerRunning}
                      onClick={() => onTimerPreset(sec)}
                    >
                      {sec / 60}m
                    </button>
                  ))}
                </div>
                <div style={{ display: 'flex', justifyContent: 'center', gap: 8 }}>
                  <button className="mac-btn primary" onClick={onTimerToggle}>
                    {timerRunning ? <Pause size={13} /> : <Play size={13} />}
                    {timerRunning ? l.pause : l.play}
                  </button>
                  <button className="mac-btn" onClick={onTimerReset}>
                    <RotateCcw size={13} />
                    {l.reset}
                  </button>
                </div>
              </div>
            )}

            {tab === 'music' && (
              <div className="mac-island-card" style={{ display: 'flex', gap: 14, alignItems: 'center' }}>
                <div
                  style={{
                    width: 64,
                    height: 64,
                    borderRadius: 12,
                    background: 'linear-gradient(135deg, #6366f1, #ec4899, #f59e0b)',
                    display: 'flex',
                    alignItems: 'center',
                    justifyContent: 'center',
                    flex: 'none',
                  }}
                >
                  <Music size={26} color="#fff" />
                </div>
                <div style={{ flex: 1, minWidth: 0 }}>
                  <div style={{ fontWeight: 650, fontSize: 14 }}>Midnight Sequoia</div>
                  <div className="mac-muted" style={{ marginBottom: 10 }}>
                    Tina Ambient · Apple Music
                  </div>
                  <div style={{ display: 'flex', alignItems: 'center', gap: 10 }}>
                    <button className="mac-btn" aria-label="Previous">
                      <SkipBack size={13} />
                    </button>
                    <button className="mac-btn primary" onClick={onMusicToggle}>
                      {musicPlaying ? <Pause size={13} /> : <Play size={13} />}
                      {musicPlaying ? l.pause : l.play}
                    </button>
                    <button className="mac-btn" aria-label="Next">
                      <SkipForward size={13} />
                    </button>
                  </div>
                </div>
              </div>
            )}

            {tab === 'mixer' && (
              <div className="mac-island-card">
                {channels.map((ch) => (
                  <div
                    key={ch.id}
                    style={{
                      display: 'grid',
                      gridTemplateColumns: '84px 1fr 42px 28px',
                      alignItems: 'center',
                      gap: 8,
                      marginBottom: 8,
                    }}
                  >
                    <span style={{ fontSize: 12, fontWeight: 500 }}>{ch.name}</span>
                    <input
                      type="range"
                      min={0}
                      max={200}
                      value={ch.muted ? 0 : ch.level}
                      onChange={(e) =>
                        onChannelChange(ch.id, { level: Number(e.target.value), muted: false })
                      }
                      style={{ width: '100%', accentColor: '#60a5fa' }}
                    />
                    <span
                      style={{
                        fontFamily: 'var(--mac-mono)',
                        fontSize: 11,
                        textAlign: 'right',
                        opacity: 0.8,
                      }}
                    >
                      {ch.muted ? '0%' : `${ch.level}%`}
                    </span>
                    <button
                      className="mac-island-close"
                      aria-label={l.mute}
                      onClick={() => onChannelChange(ch.id, { muted: !ch.muted })}
                    >
                      {ch.muted ? <VolumeX size={12} /> : <Volume2 size={12} />}
                    </button>
                  </div>
                ))}
              </div>
            )}

            {/* Floating Satellite Quick-Action Buttons */}
            <div className="mac-island-satellites">
              <div className="mac-sat-group left">
                <button
                  className="mac-sat-btn"
                  aria-label={l.aiAgents}
                  aria-pressed={tab === 'agents'}
                  onClick={() => setTab('agents')}
                  title={l.aiAgents}
                >
                  <Sparkles size={15} />
                </button>
                <button
                  className="mac-sat-btn"
                  aria-label={l.timer}
                  aria-pressed={tab === 'timer'}
                  onClick={() => setTab('timer')}
                  title={l.timer}
                >
                  <TimerIcon size={15} />
                </button>
              </div>
              <div className="mac-sat-group right">
                <button
                  className="mac-sat-btn"
                  aria-label={l.settings}
                  onClick={() => {
                    setOpen(false)
                    onOpenSettings()
                  }}
                  title={l.tinaSettings}
                >
                  <Settings size={15} />
                </button>
                <button
                  className="mac-sat-btn"
                  aria-label={l.volumeMixer}
                  aria-pressed={tab === 'mixer'}
                  onClick={() => setTab('mixer')}
                  title={l.volumeMixer}
                >
                  <Volume2 size={15} />
                </button>
              </div>
              <div className="mac-sat-bottom">
                <button
                  className="mac-sat-btn"
                  aria-label={l.nowPlaying}
                  aria-pressed={tab === 'music'}
                  onClick={() => setTab('music')}
                  title={l.nowPlaying}
                >
                  <Music size={15} />
                </button>
              </div>
            </div>
          </div>
        )}
      </div>
    </div>
  )
}
