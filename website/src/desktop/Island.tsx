import { useState } from 'react'
import { Music } from 'lucide-react'
import type { Labels } from './copy'

export default function Island({
  l,
  playing,
  onPlay,
  time,
  remaining,
  toggleTimer,
  mixer,
}: {
  l: Labels
  playing: boolean
  onPlay: () => void
  time: string
  remaining: number
  toggleTimer: () => void
  mixer: React.ReactNode
}) {
  const [page, set] = useState(0)
  return (
    <>
      <div className="td-row">
        {[l.music, l.timer, l.controls].map((name, i) => (
          <button key={name} aria-pressed={page === i} onClick={() => set(i)}>
            {name}
          </button>
        ))}
      </div>
      {page === 2 ? (
        mixer
      ) : (
        <div className="td-track">
          {page === 0 && (
            <div className="td-disc">
              <Music size={32} />
            </div>
          )}
          <strong>
            {page === 0
              ? 'Ocean Drive'
              : time ||
                (remaining === 60000
                  ? '01:00'
                  : '00:' + String(Math.ceil(remaining / 1000)).padStart(2, '0'))}
          </strong>
          <button onClick={page === 0 ? onPlay : toggleTimer}>
            {(page === 0 ? playing : time) ? l.pause : l.play}
          </button>
        </div>
      )}
    </>
  )
}
