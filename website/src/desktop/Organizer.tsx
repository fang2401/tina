import { RefreshCw, Wifi, Battery, Headphones } from 'lucide-react'
import type { Labels } from './copy'

const symbols = [RefreshCw, Wifi, Battery, Headphones]
export default function Organizer({
  l,
  zones,
  move,
  expanded,
  setExpanded,
}: {
  l: Labels
  zones: number[]
  move: (id: number, zone: number) => void
  expanded: number
  setExpanded: (zone: number) => void
}) {
  const labels = [l.visible, l.hidden, l.always]
  const icons = [l.sync, 'Wi-Fi', l.battery, 'AirPods']
  return (
    <>
      {labels.map((label, n) => (
        <div
          key={n}
          className="td-zone"
          onDragOver={(e) => e.preventDefault()}
          onDrop={(e) => {
            e.preventDefault()
            const id = e.dataTransfer.getData('application/tina-icon')
            if (/^[0-3]$/.test(id)) move(Number(id), n)
          }}
        >
          <b>{label}</b>
          {symbols.map(
            (Icon, i) =>
              zones[i] === n && (
                <label
                  className="td-row"
                  key={i}
                  draggable
                  onDragStart={(e) => e.dataTransfer.setData('application/tina-icon', String(i))}
                >
                  <Icon size={17} />
                  {icons[i]}
                  <select
                    aria-label={l.move + ' ' + icons[i]}
                    value={n}
                    onChange={(e) => move(i, Number(e.target.value))}
                  >
                    {labels.map((name, j) => (
                      <option value={j} key={j}>
                        {name}
                      </option>
                    ))}
                  </select>
                </label>
              ),
          )}
        </div>
      ))}
      <div className="td-row">
        <button aria-pressed={expanded === 1} onClick={() => setExpanded(expanded === 1 ? 0 : 1)}>
          {l.open}
        </button>
        <button aria-pressed={expanded === 2} onClick={() => setExpanded(expanded === 2 ? 0 : 2)}>
          {l.all}
        </button>
      </div>
      <div className="td-row">
        {symbols.map((Icon, i) => zones[i] <= expanded && <Icon size={18} key={i} aria-label={icons[i]} />)}
      </div>
    </>
  )
}
