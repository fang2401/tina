import { Volume2, VolumeX, Music, Video } from 'lucide-react'
import type { Labels } from './copy'

export type Volume = { level: number; muted: boolean }
export default function Mixer({
  l,
  volumes,
  setVolumes,
}: {
  l: Labels
  volumes: Volume[]
  setVolumes: (v: Volume[]) => void
}) {
  return (
    <>
      {volumes.map(({ level, muted }, i) => {
        const Icon = i ? Video : Music
        const label = i ? 'FaceTime' : l.music
        const update = (v: Volume) => setVolumes(volumes.map((app, n) => (n === i ? v : app)))
        return (
          <div key={i} className="td-zone">
            <div className="td-row">
              <Icon />
              {label}
              <b>{muted ? 0 : level}%</b>
            </div>
            <div className="td-row">
              <button
                aria-label={l.mute + ' ' + label}
                aria-pressed={muted}
                onClick={() => update({ level, muted: !muted })}
              >
                {muted ? <VolumeX /> : <Volume2 />}
              </button>
              <input
                type="range"
                aria-label={label}
                min="0"
                max="200"
                value={level}
                onChange={(e) => update({ level: Number(e.target.value), muted: false })}
              />
            </div>
          </div>
        )
      })}
    </>
  )
}
