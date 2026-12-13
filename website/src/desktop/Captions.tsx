import { useEffect, useState } from 'react'
import { Play, Pause } from 'lucide-react'
import type { Labels } from './copy'

const lines = [
  ['Light travels in waves.', '光以波的形式传播。'],
  ['Blue light has shorter waves.', '蓝光的波长较短。'],
  ['It scatters in the atmosphere.', '它在大气中散射。'],
  ['That is why the sky looks blue.', '所以天空看起来是蓝色的。'],
]
export default function Captions({ l, visible }: { l: Labels; visible: boolean }) {
  const [mode, setMode] = useState(2)
  const [tick, setTick] = useState(0)
  const [playing, setPlaying] = useState(false)
  const [offline, setOffline] = useState(false)
  const end = lines.length * 4
  useEffect(() => {
    const hide = () => {
      if (document.hidden) setPlaying(false)
    }
    document.addEventListener('visibilitychange', hide)
    return () => document.removeEventListener('visibilitychange', hide)
  }, [])
  useEffect(() => {
    if (!playing || !visible) return
    const id = setInterval(() => setTick((n) => Math.min(end, n + 1)), 1000)
    return () => clearInterval(id)
  }, [playing, visible, end])
  useEffect(() => {
    if (tick === end) setPlaying(false)
  }, [tick, end])
  const [en, zh] = lines[Math.min(lines.length - 1, Math.floor(tick / 4))]
  return (
    <>
      <div className="td-sky">
        <div aria-live="polite">
          {(offline || mode !== 1) && <span>{en}</span>}
          {!offline && mode !== 0 && <span>{zh}</span>}
        </div>
      </div>
      <div className="td-row">
        <button
          aria-label={playing ? l.pause : l.play}
          onClick={() => {
            if (tick === end) setTick(0)
            setPlaying(!playing)
          }}
        >
          {playing ? <Pause /> : <Play />}
        </button>
        <progress value={tick} max={end} />
        <small>0:{String(tick).padStart(2, '0')}</small>
      </div>
      <div className="td-row">
        {[l.original, l.translation, l.bilingual].map((label, i) => (
          <button key={i} aria-pressed={mode === i} onClick={() => setMode(i)}>
            {label}
          </button>
        ))}
      </div>
      <label className="td-row">
        <input type="checkbox" checked={offline} onChange={(e) => setOffline(e.target.checked)} />
        {l.translation} · {l.unavailable}
      </label>
    </>
  )
}
