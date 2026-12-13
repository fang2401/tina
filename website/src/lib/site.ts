import { existsSync, readFileSync } from 'node:fs'
import { articles, copy, type Article } from '../content'
import catalog from '../../data/catalog.json'
import release from '../../data/release.json'
import permissions from '../../data/permissions.json'
import notes from '../../data/notes.json'

export { release, notes }
export const repo = 'https://github.com/zbl-jerry/tina'
export const root = import.meta.env.BASE_URL.replace(/\/?$/, '/')
export const icon = root + 'tina.png'
export const languages = {
  'zh-Hans': '简体中文', 'en-US': 'English', 'zh-TW': '繁體中文（台灣）', 'zh-HK': '繁體中文（香港）',
  de: 'Deutsch', es: 'Español', fr: 'Français', it: 'Italiano', ja: '日本語', ko: '한국어',
  'pt-BR': 'Português', ru: 'Русский', sk: 'Slovenčina', tr: 'Türkçe', uk: 'Українська'
}
export type Locale = keyof typeof languages
export const locales = Object.keys(languages) as Locale[]
export const prefix = (l: Locale) => l === 'zh-Hans' ? '' : l === 'en-US' ? 'en/' : l.toLowerCase() + '/'
export const baseFor = (l: Locale) => root + prefix(l)
export const pages = ['', 'features', 'guide', 'changelog', 'privacy', 'playground'] as const
export const scenes: Record<string, string> = {
  menuBarOrganizer:'organizer', captions:'captions', switcher:'window-groups', notch:'island', mixer:'mixer'
}
export const presets = Object.fromEntries(catalog.presets.map(p => [p.id,p.featureIds]))
export const guidePath = (id: string) => 'guide/' + id + '/'
export const noteLocale = (l: Locale) => l === 'zh-Hans' || l === 'zh-TW' || l === 'zh-HK' ? l : 'en-US'
const verified = '.astro/download.json'
const href = existsSync(verified) && JSON.parse(readFileSync(verified,'utf8')).href
export const downloadURL = href === release.href ? release.href : repo + '/releases'
export const system = 'Apple Silicon · macOS ' + release.minimumOS + '+'

function localize(locale: Locale) {
  const t = copy(locale)
  const lessons = articles(locale)
  const groups = catalog.groups.map(g => ({id:g.id, title:g.title[locale]}))
  const grants = Object.entries(permissions).map(([id, p]) => ({
    id, title:p.title[locale], description:p.description[locale]
  }))
  const features = catalog.features.map(f => {
    const category = groups.find(g => g.id === f.group)!
    const title = f.title[locale]
    const description = f.description[locale]
    const scene = scenes[f.id]
    const related = lessons.find(a=>a.scene && a.scene === scene)
    const aliases = f.id === 'switcher' ? '窗口组 視窗群組 window groups' : ''
    const access = grants.filter(p=>f.catalogPermissions.includes(p.id) ||
      (f.id === 'menuBarOrganizer' && ['accessibility','screenRecording'].includes(p.id)))
    return {id:f.id, title, description, beta:f.beta, group:category.title, groupId:category.id,
      search:[title,f.title['en-US'],description,aliases,related?.title,f.id].join(' '), access, scene}
  })
  const references: Article[] = features.map(f => {
    const how = lessons.find(a => a.scene && a.scene === f.scene)
    const steps = [
      {id:'about', text: f.description},
      {id:'setup', text:[t.features,f.group,f.title,t.install].join(' → ')},
      ...(how?.steps || []),
      ...f.access.map(p => ({id:p.id,text:p.title + ' · ' + p.description})),
    ]
    return {id:'ref-'+f.id, title:f.title, steps, scene:f.scene}
  })
  return {t, lessons, groups, grants, features, references, allArticles:[...lessons,...references]}
}
type Content = ReturnType<typeof localize>
const cache = new Map<Locale, Content>()
export function content(locale: Locale) {
  if(!cache.has(locale)) cache.set(locale, localize(locale))
  return cache.get(locale)!
}
