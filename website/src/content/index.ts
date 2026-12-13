import { readFileSync } from 'node:fs'
import labels from './copy.json' with { type: 'json' }

export function copy(locale: string) {
  if (!Object.hasOwn(labels, locale)) throw Error(`Missing interface translation: ${locale}`)
  return labels[locale as keyof typeof labels]
}

const scenes: Record<string, string> = {
  'menu-bar': 'organizer', 'live-captions': 'captions', 'window-groups': 'window-groups',
  island: 'island', mixer: 'mixer', presets: 'presets'
}

export interface Article {
  id: string
  title: string
  scene?: string
  steps: { id: string, text: string }[]
}

export function articles(locale: string): Article[] {
  if (!Object.hasOwn(labels, locale)) throw Error(`Unknown guide locale: ${locale}`)
  const source = readFileSync(`src/content/guide/${locale}.md`, 'utf8')
  const seen = new Set<string>()
  return source.replace(/\r\n/g, '\n').trim().split(/^## /m).filter(Boolean).map(section => {
    const [heading, ...lines] = section.trim().split(/\n+/)
    const [, title, id] = heading!.match(/^(.+) \{#([a-z-]+)\}$/) ?? []
    if (!title || !id || seen.has(id) || !lines.length) throw Error(`Invalid guide heading: ${heading}`)
    seen.add(id)
    const steps = lines.map(line => {
      const [, anchor, text] = line.match(/^- \{#([a-z-]+)\} (.+)$/) ?? []
      if (!anchor || !text) throw Error(`Invalid guide step: ${line}`)
      return { id: anchor, text }
    })
    if (new Set(steps.map(s => s.id)).size !== steps.length) throw Error(`Duplicate step: ${id}`)
    return { id, title, ...(scenes[id] ? { scene: scenes[id] } : {}), steps }
  })
}
