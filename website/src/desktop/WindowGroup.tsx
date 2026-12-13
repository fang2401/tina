import { useState } from 'react'
import { FileText, Code, Monitor, X } from 'lucide-react'
import type { Labels } from './copy'

export default function WindowGroup({ l }: { l: Labels }) {
  const labels = [l.docs, l.editor, 'Safari']
  const glyphs = [FileText, Code, Monitor]
  const [order, arrange] = useState([2, 1, 0])
  const [selection, select] = useState<number[]>([])
  const [saved, save] = useState<number[]>([])
  const [result, setResult] = useState('')
  function raise() {
    const matches = saved.filter((id) => order.filter((value) => value === id).length === 1)
    arrange([...order.filter((id) => !matches.includes(id)), ...matches])
    setResult(l.skipped + ' ' + (saved.length - matches.length))
  }
  return (
    <>
      <div className="td-stack">
        {order.map((id, i) => {
          const Glyph = glyphs[id]
          return (
            <div key={id} style={{ left: 8 + i * 12 + '%', top: i * 34 + 12 }}>
              <div className="td-row">
                <Glyph />
                {labels[id]}
                <button
                  aria-label={l.close + ' ' + labels[id]}
                  onClick={() => arrange(order.filter((n) => n !== id))}
                >
                  <X />
                </button>
              </div>
              <i />
              <i />
            </div>
          )
        })}
      </div>
      <div className="td-row">
        {labels.map((s, id) => (
          <label key={id}>
            <input
              type="checkbox"
              checked={selection.includes(id)}
              disabled={!order.includes(id)}
              onChange={(e) =>
                select(e.target.checked ? [...selection, id] : selection.filter((n) => n !== id))
              }
            />
            {s}
          </label>
        ))}
      </div>
      <div className="td-row">
        <button
          disabled={!selection.length}
          onClick={() => {
            save(selection)
            setResult(l.saved)
          }}
        >
          {l.save}
        </button>
        <button onClick={() => arrange([...order].reverse())}>{l.shuffle}</button>
        <button className="td-primary" disabled={!saved.length} onClick={raise}>
          {l.raise}
        </button>
      </div>
      <p aria-live="polite">
        {result} {saved.map((i) => labels[i]).join(' → ')}
      </p>
    </>
  )
}
