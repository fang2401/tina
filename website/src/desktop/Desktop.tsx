import {
  Component,
  type ComponentType,
  lazy,
  Suspense,
  useEffect,
  useRef,
  useState,
  type ReactNode,
} from 'react'
import {
  RefreshCw,
  Wifi,
  Battery,
  Headphones,
  AppWindow,
  BookOpen,
  ChevronRight,
  PanelTop,
  Captions as CC,
  Download,
  RotateCcw,
  Settings,
  AudioLines,
  LayoutGrid,
  HelpCircle,
  Music,
  Sun,
  Image,
  Layers,
  ArrowUpRight,
  RectangleHorizontal,
} from 'lucide-react'
import type { Volume } from './Mixer'
import { copy, type Labels } from './copy'
import './desktop.css'

const symbols = [RefreshCw, Wifi, Battery, Headphones]

// React.lazy caches rejected promises. Replace only the failed window's loader.
function scene<P extends object>(load: () => Promise<{ default: ComponentType<P> }>) {
  return function LazyScene(props: P) {
    const [View] = useState(() => lazy(load))
    return (
      <Suspense fallback={<progress />}>
        <View {...props} />
      </Suspense>
    )
  }
}

const Organizer = scene(() => import('./Organizer'))
const Captions = scene(() => import('./Captions'))
const WindowGroup = scene(() => import('./WindowGroup'))
const Mixer = scene(() => import('./Mixer'))
const Island = scene(() => import('./Island'))

type Reading = { id: string; step: number; scroll: number }
type Article = { id: string; title: string; steps: { id: string; text: string }[]; scene?: string }
type Feature = { id: string; title: string; group: string; description: string }
type Props = {
  locale: string
  base: string
  icon: string
  features: Feature[]
  presets: Record<string, string[]>
  articles: Article[]
}
const apps = {
  organizer: { feature: 'menuBarOrganizer', icon: PanelTop },
  captions: { feature: 'captions', icon: CC },
  'window-groups': { feature: 'switcher', icon: AppWindow },
  island: { feature: 'notch', icon: RectangleHorizontal },
  mixer: { feature: 'mixer', icon: AudioLines },
  presets: { feature: '', icon: Layers },
}
type Scene = keyof typeof apps
const scenes = Object.keys(apps) as Scene[]
function isScene(s: string): s is Scene {
  return scenes.some((n) => n === s)
}
type App = Scene | 'guide' | 'panel' | 'settings'
const defaultZones = [0, 0, 0, 1]
const defaults = (): Volume[] => [
  { level: 75, muted: false },
  { level: 100, muted: false },
]
const contains = (s: string, query: string) => s.toLowerCase().includes(query.trim().toLowerCase())

class Boundary extends Component<{ children: ReactNode; label: string }, { failed: boolean }> {
  state = { failed: false }
  static getDerivedStateFromError() {
    return { failed: true }
  }
  render() {
    return this.state.failed ? (
      <button onClick={() => this.setState({ failed: false })}>{this.props.label}</button>
    ) : (
      this.props.children
    )
  }
}

function clamp(box: HTMLElement, parent: HTMLElement, x: number, y: number) {
  box.style.left = Math.max(0, Math.min(x, parent.clientWidth - box.offsetWidth)) + 'px'
  box.style.top = Math.max(0, Math.min(y, parent.clientHeight - box.offsetHeight)) + 'px'
}

function Frame({
  id,
  title,
  l,
  children,
  front,
  z,
  open,
  close,
  hide,
}: {
  id: App
  title: string
  l: Labels
  children: ReactNode
  front: boolean
  z: number
  open: () => void
  close: () => void
  hide: () => void
}) {
  const ref = useRef<HTMLDivElement>(null)
  const drag = useRef<{ x: number; y: number } | null>(null)
  const [max, setMax] = useState(false)
  useEffect(() => {
    const box = ref.current!
    const parent = box.parentElement!
    const resize = new ResizeObserver(() => {
      if (box.style.top && !max) clamp(box, parent, box.offsetLeft, box.offsetTop)
    })
    resize.observe(parent)
    resize.observe(box)
    return () => resize.disconnect()
  }, [max])
  return (
    <div
      className={'td-window td-' + id}
      ref={ref}
      style={{ zIndex: z }}
      hidden={z < 0}
      data-front={front}
      data-max={max}
      aria-label={title}
      role="region"
      onPointerDownCapture={open}
      onFocusCapture={open}
    >
      <div
        className="td-head"
        onPointerDown={(e) => {
          if (max || (e.target as Element).closest('button')) return
          e.currentTarget.setPointerCapture(e.pointerId)
          drag.current = { x: e.clientX - ref.current!.offsetLeft, y: e.clientY - ref.current!.offsetTop }
        }}
        onLostPointerCapture={() => (drag.current = null)}
        onPointerMove={(e) => {
          if (!drag.current) return
          const box = ref.current!,
            parent = box.parentElement!
          clamp(box, parent, e.clientX - drag.current.x, e.clientY - drag.current.y)
        }}
      >
        <button aria-label={l.close} onClick={close} />
        <button aria-label={l.minimize} onClick={hide} />
        <button aria-label={l.zoom} onClick={() => setMax(!max)} />
        <strong>{title}</strong>
      </div>
      <div className="td-body">
        <Boundary label={l.retry}>{children}</Boundary>
      </div>
    </div>
  )
}

function Presets({
  l,
  presets,
  features,
  installed,
  apply,
}: {
  l: Labels
  presets: Props['presets']
  features: Feature[]
  installed: string[]
  apply: (ids: string[]) => void
}) {
  const [key, choose] = useState('')
  const next = presets[key] || []
  const lists = [next.filter((n) => !installed.includes(n)), installed.filter((n) => !next.includes(n))]
  return (
    <>
      <div className="td-row">
        {Object.keys(presets).map((k) => (
          <button key={k} aria-pressed={key === k} onClick={() => choose(k)}>
            {l[k as 'windows' | 'essential' | 'battery'] || k}
          </button>
        ))}
      </div>
      {key && (
        <>
          <div className="td-row">
            <button
              className="td-primary"
              onClick={() => {
                apply(next)
                choose('')
              }}
            >
              {l.apply}
            </button>
            <button onClick={() => choose('')}>{l.cancel}</button>
          </div>
          {lists.map((list, i) => (
            <div key={i} className="td-zone">
              <b>
                {i ? l.remove : l.install} · {list.length}
              </b>
              <p>{list.map((n) => features.find((f) => f.id === n)?.title).join(' · ')}</p>
            </div>
          ))}
        </>
      )}
      <b>
        {l.features} · {installed.length}
      </b>
      <p>{installed.map((n) => features.find((f) => f.id === n)?.title).join(' · ')}</p>
    </>
  )
}

export default function Desktop({ locale, base, icon, features, presets, articles }: Props) {
  const l = copy(locale)
  const [ready, setReady] = useState(false)
  useEffect(() => setReady(true), [])
  const titles = (id: App) =>
    id === 'panel'
      ? 'Tina'
      : id === 'guide'
        ? l.guide
        : id === 'settings'
          ? l.settings
          : id === 'presets'
            ? l.features
            : features.find((f) => f.id === apps[id].feature)?.title || id
  const [invalid, invalidRoute] = useState(false)
  const [windows, stack] = useState<App[]>(['panel'])
  const [hidden, minimize] = useState<App[]>([])
  const [epoch, refresh] = useState(0)
  const [versions, version] = useState<Record<string, number>>({})
  const [dark, setDark] = useState(false),
    [wallpaper, wall] = useState(false)
  const [zones, setZones] = useState(defaultZones),
    [expanded, expand] = useState(0)
  const [volumes, setVolumes] = useState(defaults)
  const [remaining, hold] = useState(60000)
  const [playing, play] = useState(false),
    [end, start] = useState(0),
    [now, tick] = useState(0)
  const [query, search] = useState(''),
    [filter, filterBy] = useState('')
  const [current, read] = useState(''),
    [step, jump] = useState(0)
  const [history, remember] = useState<Reading[]>([])
  const [future, forward] = useState<Reading[]>([])
  const [filterGuide, chooseType] = useState('all')
  const [stepMissing, missing] = useState(false)
  const restoreScroll = useRef<number | null>(null)
  const guideList = useRef<HTMLDivElement>(null)
  useEffect(() => {
    const container = guideList.current?.parentElement
    if (!container) return
    const el = guideList.current?.querySelector<HTMLElement>('[aria-pressed=true].td-step')
    container.scrollTop = restoreScroll.current ?? (el ? Math.max(0, el.offsetTop - 230) : 0)
    restoreScroll.current = null
  }, [step, current, query])
  const [disabled, disable] = useState<string[]>([])
  const initial = [
    ...new Set([...presets.essential, ...scenes.map((id) => apps[id].feature).filter(Boolean)]),
  ]
  const [installed, install] = useState(initial)
  const active = (f: string) => !f || (installed.includes(f) && !disabled.includes(f))
  const visible = windows.filter((id) => !hidden.includes(id))
  const top = visible.at(-1)
  const selected = articles.find((a) => a.id === current)
  const selectedScene = selected?.scene
  const total = Math.max(0, Math.ceil((end - now) / 1000))
  const time = total
    ? String(Math.floor(total / 60)).padStart(2, '0') + ':' + String(total % 60).padStart(2, '0')
    : ''
  const mixer = <Mixer {...{ l, volumes, setVolumes }} />
  function open(id: App) {
    stack((prev) => (prev.at(-1) === id ? prev : [...prev.filter((i) => i !== id), id]))
    minimize((prev) => (prev.includes(id) ? prev.filter((i) => i !== id) : prev))
  }
  function bookmark(): Reading {
    return { id: current, step, scroll: guideList.current?.parentElement?.scrollTop ?? 0 }
  }
  function restore(entry?: Reading) {
    read(entry?.id ?? '')
    jump(entry?.step ?? 0)
    restoreScroll.current = entry?.scroll ?? null
    search('')
    missing(false)
  }
  function guide(article?: Article, anchor?: string) {
    if (article) {
      if (current && current !== article.id) {
        remember([...history, bookmark()])
        forward([])
      }
      missing(Boolean(anchor) && !article.steps.some((s) => s.id === anchor))
      read(article.id)
      jump(
        Math.max(
          0,
          article.steps.findIndex((s) => s.id === anchor),
        ),
      )
      search('')
    }
    open('guide')
  }
  function launch(scene: Scene) {
    invalidRoute(false)
    open(scene)
    const url = new URL(location.href)
    if (selected?.scene === scene) {
      url.searchParams.set('guide', selected.id)
      url.searchParams.set('step', selected.steps[step]?.id || '')
    } else {
      url.searchParams.delete('guide')
      url.searchParams.delete('step')
    }
    url.hash = scene
    if (url.href !== location.href) window.history.pushState(null, '', url)
  }
  useEffect(() => {
    const route = () => {
      const q = new URLSearchParams(location.search)
      const a = articles.find((item) => item.id === q.get('guide'))
      if (a) guide(a, q.get('step') || '')
      const id = location.hash.slice(1)
      invalidRoute(Boolean(id && !isScene(id)) || Boolean(q.get('guide') && !a))
      if (isScene(id)) open(id)
      else if (!a) open('panel')
    }
    route()
    window.addEventListener('popstate', route)
    return () => window.removeEventListener('popstate', route)
  }, [articles])
  useEffect(() => {
    if (!end) return
    const interval = setInterval(() => {
      tick(Date.now())
      if (Date.now() >= end) {
        start(0)
        hold(60000)
      }
    }, 250)
    return () => clearInterval(interval)
  }, [end])
  useEffect(() => {
    if (!active('notch')) {
      start(0)
      hold(60000)
      play(false)
    }
  }, [installed, disabled])
  function reset(id: Scene) {
    if (id === 'organizer') {
      setZones(defaultZones)
      expand(0)
    }
    if (id === 'mixer') setVolumes(defaults())
    if (id === 'island') {
      start(0)
      hold(60000)
      play(false)
    }
    if (id === 'presets') {
      install(initial)
      disable([])
    }
    version((prev) => ({ ...prev, [id]: (prev[id] || 0) + 1 }))
  }
  function resetAll() {
    scenes.forEach(reset)
    refresh((v) => v + 1)
    invalidRoute(false)
    wall(false)
    setDark(false)
    stack(['panel'])
    minimize([])
    read('')
    remember([])
    forward([])
    chooseType('all')
    jump(0)
    search('')
    filterBy('')
    window.history.replaceState(null, '', location.pathname)
  }
  function drawScene(id: Scene) {
    const feature = apps[id].feature
    if (!active(feature))
      return (
        <button
          className="td-primary"
          onClick={() => {
            if (!installed.includes(feature)) install([...installed, feature])
            disable(disabled.filter((f) => f !== feature))
          }}
        >
          {installed.includes(feature) ? l.enable : l.install} · {titles(id)}
        </button>
      )
    switch (id) {
      case 'organizer':
        return (
          <Organizer
            {...{ l, zones, expanded }}
            setExpanded={expand}
            move={(id, zone) => setZones(zones.map((v, i) => (id === i ? zone : v)))}
          />
        )
      case 'mixer':
        return mixer
      case 'captions':
        return <Captions l={l} visible={!hidden.includes(id)} />
      case 'window-groups':
        return <WindowGroup l={l} />
      case 'island':
        return (
          <Island
            {...{ l, time, playing, remaining }}
            onPlay={() => play(!playing)}
            toggleTimer={() => {
              const at = Date.now()
              tick(at)
              if (end) {
                hold(Math.max(0, end - at) || 60000)
                start(0)
              } else start(at + remaining)
            }}
            mixer={
              active('mixer') ? mixer : <button onClick={() => launch('mixer')}>{titles('mixer')}</button>
            }
          />
        )
      case 'presets':
        return (
          <Presets
            {...{ l, presets, installed, features }}
            apply={(ids) => {
              install(ids)
              disable([])
            }}
          />
        )
    }
  }
  function content(id: App) {
    if (id === 'panel')
      return (
        <>
          <div className="td-intro">
            <img src={icon} alt="" />
            <div>
              <strong>Tina</strong>
              <small>{l.notice}</small>
            </div>
          </div>
          {invalid && <p role="status">{l.unavailable}</p>}
          <div className="td-grid">
            {scenes.map((s) => {
              const Glyph = apps[s].icon
              return (
                <button key={s} onClick={() => launch(s)} data-app={s}>
                  <span>
                    <Glyph />
                  </span>
                  {titles(s)}
                  {!active(apps[s].feature) && <small>＋</small>}
                </button>
              )
            })}
          </div>
          <div className="td-row">
            <button onClick={() => guide()}>
              <BookOpen />
              {l.guide}
            </button>
            <button onClick={() => open('settings')}>
              <Settings />
              {l.settings}
            </button>
          </div>
        </>
      )
    if (id === 'settings')
      return (
        <>
          <div className="td-row">
            <button onClick={() => setDark(!dark)}>
              <Sun />
              {l.theme}
            </button>
            <button onClick={() => wall(!wallpaper)}>
              <Image />
              {l.wallpaper}
            </button>
            <button onClick={resetAll}>
              <RotateCcw />
              {l.reset}
            </button>
          </div>
          <button className="td-primary" onClick={() => launch('presets')}>
            {l.features} · {installed.length}
          </button>
          <input
            aria-label={l.search}
            placeholder={l.search}
            type="search"
            value={filter}
            onChange={(e) => filterBy(e.target.value)}
          />
          {features
            .filter((f) => contains(f.title, filter))
            .map((f) => (
              <div key={f.id} className="td-setting">
                <b>{f.title}</b>
                <button
                  onClick={() =>
                    install(
                      installed.includes(f.id) ? installed.filter((k) => k !== f.id) : [...installed, f.id],
                    )
                  }
                >
                  {installed.includes(f.id) ? l.remove : l.install}
                </button>
                {installed.includes(f.id) && (
                  <button
                    aria-pressed={active(f.id)}
                    onClick={() =>
                      disable(active(f.id) ? [...disabled, f.id] : disabled.filter((k) => k !== f.id))
                    }
                  >
                    {active(f.id) ? l.disable : l.enable}
                  </button>
                )}
                <button
                  onClick={() => guide(articles.find((a) => a.id === 'ref-' + f.id))}
                  aria-label={l.guide + ' ' + f.title}
                >
                  <HelpCircle />
                </button>
              </div>
            ))}
        </>
      )
    if (id === 'guide') {
      const result = articles.filter(
        (a) =>
          (filterGuide === 'all' || (filterGuide === 'reference') === a.id.startsWith('ref-')) &&
          contains([a.title, ...a.steps.map((s) => s.text)].join(' '), query),
      )
      return (
        <div ref={guideList}>
          <div className="td-row">
            <button
              onClick={() => {
                if (current) forward([...future, bookmark()])
                restore(history.at(-1))
                remember(history.slice(0, -1))
              }}
            >
              {l.back}
            </button>
            <button
              disabled={!future.length}
              onClick={() => {
                if (current) remember([...history, bookmark()])
                restore(future.at(-1))
                forward(future.slice(0, -1))
              }}
              aria-label={l.next}
            >
              <ChevronRight />
            </button>
            <input
              aria-label={l.search}
              type="search"
              value={query}
              placeholder={l.search}
              onChange={(e) => search(e.target.value)}
            />
            <a href={base + 'guide/'} aria-label={l.open}>
              <ArrowUpRight />
            </a>
          </div>
          {(!selected || query) && (
            <div className="td-row">
              {[
                ['all', l.all],
                ['tutorial', l.guide],
                ['reference', l.features],
              ].map(([type, label]) => (
                <button key={type} aria-pressed={type === filterGuide} onClick={() => chooseType(type)}>
                  {label}
                </button>
              ))}
            </div>
          )}
          {selected && !query ? (
            <>
              {stepMissing && <p>{l.unavailable}</p>}
              <h3>{selected.title}</h3>
              <div className="td-row">
                {selectedScene && isScene(selectedScene) && (
                  <button className="td-primary" onClick={() => launch(selectedScene)}>
                    {l.tryIt}
                  </button>
                )}
                <a href={base + 'guide/' + selected.id + '/#' + (selected.steps[step]?.id || '')}>
                  {l.open} ↗
                </a>
              </div>
              {selected.steps.map((s, i) => (
                <button className="td-step" key={s.id} onClick={() => jump(i)} aria-pressed={i === step}>
                  {i + 1}. {s.text}
                </button>
              ))}
              <button disabled={step >= selected.steps.length - 1} onClick={() => jump(step + 1)}>
                {l.next}
              </button>
            </>
          ) : result.length ? (
            result.map((a) => (
              <button className="td-step" key={a.id} onClick={() => guide(a)}>
                {a.title}
                <ChevronRight />
              </button>
            ))
          ) : (
            <p>{l.empty}</p>
          )}
        </div>
      )
    }
    const article = articles.find((a) => a.scene === id)
    return (
      <>
        <div className="td-row">
          <button onClick={() => (article?.id === current ? open('guide') : guide(article))}>
            <BookOpen />
            {l.guide}
          </button>
          <button onClick={() => reset(id)}>
            <RotateCcw />
            {l.reset}
          </button>
        </div>
        <div key={versions[id] || 0}>{drawScene(id)}</div>
      </>
    )
  }
  return (
    <div
      className={ready ? 'tina-desktop desktop-ready' : 'tina-desktop'}
      data-dark={dark}
      data-wall={wallpaper}
    >
      <div className="td-bar">
        <button onClick={() => open('panel')}>
          <img src={icon} alt="Tina" />
          <strong>Tina</strong>
        </button>
        <button aria-label={l.settings} onClick={() => open('settings')}>
          <Settings />
        </button>
        <span className="td-note">{l.notice}</span>
        {active('notch') && (
          <button
            className="td-notch"
            onClick={() => (top === 'island' ? minimize([...hidden, 'island']) : launch('island'))}
            aria-label={titles('island')}
          >
            {playing && <Music />}
            {time || <AudioLines />}
          </button>
        )}
        <button
          className="td-status"
          onClick={() => (active('menuBarOrganizer') ? expand(expanded ? 0 : 1) : launch('organizer'))}
          aria-label={titles('organizer')}
        >
          <ChevronRight />
          {symbols.map(
            (Icon, i) => (active('menuBarOrganizer') ? zones[i] <= expanded : i > 0) && <Icon key={i} />,
          )}
        </button>
        <a href={base} aria-label={l.exit}>
          {l.exit}
        </a>
      </div>
      <div className="td-space">
        <div className="td-shortcuts">
          <button onClick={() => open('panel')}>
            <img src={icon} alt="" />
            Tina
          </button>
          <button onClick={() => guide()}>
            <span>
              <BookOpen />
            </span>
            {l.guide}
          </button>
          <a href={base + '#download'}>
            <span>
              <Download />
            </span>
            {l.download}
          </a>
        </div>
        {windows.map((id) => (
          <Frame
            key={epoch + id}
            id={id}
            title={titles(id)}
            l={l}
            z={hidden.includes(id) ? -1 : windows.indexOf(id) + 1}
            front={id === top}
            open={() => open(id)}
            close={() => stack(windows.filter((w) => w !== id))}
            hide={() => minimize([...hidden, id])}
          >
            {content(id)}
          </Frame>
        ))}
      </div>
      <div className="td-dock">
        {(['panel', 'guide', 'settings', ...scenes] as App[]).map((id) => {
          const Glyph =
            id === 'panel'
              ? LayoutGrid
              : id === 'guide'
                ? BookOpen
                : id === 'settings'
                  ? Settings
                  : apps[id].icon
          return (
            <button
              key={id}
              title={titles(id)}
              aria-label={titles(id)}
              data-app={id}
              data-running={windows.includes(id)}
              onClick={() => (isScene(id) ? launch(id) : open(id))}
            >
              {id === 'panel' ? <img src={icon} alt="Tina" /> : <Glyph />}
            </button>
          )
        })}
      </div>
    </div>
  )
}
