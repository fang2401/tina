// Verify static routes, assets and fragments without a running server.
import assert from 'node:assert/strict'
import { readFileSync, writeFileSync, readdirSync } from 'node:fs'
import { articles, copy } from '../src/content/index.ts'
import catalog from '../data/catalog.json' with { type: 'json' }
import notes from '../data/notes.json' with { type: 'json' }
import release from '../data/release.json' with { type: 'json' }
import grants from '../data/permissions.json' with { type: 'json' }

const isCloudflare = Boolean(process.env.CF_PAGES)
const origin = new URL(process.env.SITE_ORIGIN || process.env.CF_PAGES_URL || 'https://zbl-jerry.github.io').origin
const base = (process.env.SITE_BASE ?? (isCloudflare ? '/' : '/tina')).replace(/\/?$/, '/')
const catalogLocales = new Set(Object.keys(catalog.features[0].title))
const locales = Object.keys(JSON.parse(readFileSync('src/content/copy.json', 'utf8')))
assert.equal(locales.length, 15)
for (const locale of locales) assert(catalogLocales.has(locale), 'Missing catalog locale: ' + locale)
assert.match(release.sourceCommit, /^[0-9a-f]{40}$/)
assert.equal(release.tag, 'v' + release.version)
for (const snapshot of [catalog, notes, release]) {
  assert.equal(snapshot.schemaVersion, 1)
  assert.equal(snapshot.tag, release.tag)
  assert.equal(snapshot.sourceCommit, release.sourceCommit)
}
assert.equal(notes.versions[0].version, release.version)
function ids(rows, name) {
  const result = new Set(rows.map(row => row.id))
  assert(result.size && result.size === rows.length && !result.has(undefined), 'Invalid IDs in ' + name)
  return result
}
const features = ids(catalog.features, 'features')
const groups = ids(catalog.groups, 'groups')
ids(catalog.presets, 'presets')
for (const feature of catalog.features) {
  assert(groups.has(feature.group), feature.id)
  assert.equal(typeof feature.beta, 'boolean')
  for (const key of feature.catalogPermissions) assert(Object.hasOwn(grants, key), key)
}
for (const preset of catalog.presets) {
  for (const id of preset.featureIds) assert(features.has(id), id)
}

const lessons = articles('en-US')
const structure = rows => rows.map(a => [a.id, ...a.steps.map(s => s.id)])
const scenes = new Set(lessons.map(a => a.scene).filter(Boolean))
assert.equal(scenes.size, 6)
assert.equal(lessons.length, 8)
const review = JSON.parse(readFileSync(`data/changes/${release.version}.json`, 'utf8'))
assert(review.tag === release.tag && review.changes.length)
for (const change of review.changes) {
  assert(change.decision?.trim() && change.reason?.trim() && change.review.length)
  for (const id of change.featureIds) assert(features.has(id), 'Unknown feature ' + id)
  for (const target of change.review) {
    if (target.startsWith('scene/')) assert(scenes.has(target.slice(6)), target)
    if (target.startsWith('guide/')) assert(lessons.some(a => a.id === target.slice(6)), target)
  }
}
for (const row of notes.versions) {
  assert.match(row.version, /^\d+\.\d+\.\d+$/)
  assert.match(row.date, /^\d{4}-\d\d-\d\d$/)
  for (const section of row.sections) {
    for (const entry of [section.title, ...section.items]) {
      for (const lang of ['en-US', 'zh-Hans', 'zh-HK', 'zh-TW']) assert(entry[lang]?.trim(), row.version)
    }
  }
}

const pages = new Map()
const paths = ['', 'features/', 'guide/', 'privacy/', 'changelog/', 'playground/',
  ...lessons.map(a => 'guide/' + a.id + '/'), ...Array.from(features, id => 'guide/ref-' + id + '/')]
for (const locale of locales) {
  const labels = copy(locale)
  for (const key of Object.keys(copy('en-US'))) assert(labels[key]?.trim(), locale + '/' + key)
  for (const row of [...catalog.groups, ...catalog.features, ...Object.values(grants)]) {
    assert(row.title[locale]?.trim(), 'Missing title in ' + locale)
    if ('description' in row) assert(row.description[locale]?.trim(), 'Missing description in ' + locale)
  }
  assert.deepEqual(structure(articles(locale)), structure(lessons), locale)
  const prefix = locale === 'zh-Hans' ? '' : locale === 'en-US' ? 'en/' : locale.toLowerCase() + '/'
  for (const path of paths) pages.set(base + prefix + path, locale)
}

const files = new Set(readdirSync('dist', {recursive:true}).map(name => base + name))
files.add(base + 'sitemap.xml')
const anchors = new Map()
const fragments = []
const sitemap = []
for (const [path, locale] of pages) {
  const html = readFileSync('dist/' + path.slice(base.length) + 'index.html', 'utf8')
  assert(html.includes(`lang="${locale}"`), path)
  const canonical = html.match(/<link\b[^>]*rel="canonical"[^>]*href="([^"]+)"/)?.[1]
  assert.equal(canonical, origin + path, 'Wrong canonical URL for ' + path)
  sitemap.push(`  <url><loc>${canonical}</loc></url>`)
  anchors.set(path, new Set(Array.from(html.matchAll(/\sid="([^"]+)"/g), match => match[1])))
  for (const [, value] of html.matchAll(/<(?:a|link|img|script)\b[^>]*?\s(?:href|src)="([^"]*)"/g)) {
    const url = new URL(value.replaceAll('&amp;', '&'), canonical)
    if (url.origin !== origin) continue
    assert(pages.has(url.pathname) || files.has(url.pathname), `Broken link from ${path} to ${value}`)
    if (url.hash) fragments.push([path, url.pathname, decodeURIComponent(url.hash.slice(1))])
  }
}
for (const [source, path, id] of fragments) {
  assert(anchors.get(path)?.has(id), `Missing anchor from ${source} to ${path}#${id}`)
}
writeFileSync('dist/sitemap.xml', `<?xml version="1.0" encoding="UTF-8"?>
<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">
${sitemap.join('\n')}
</urlset>
`)
writeFileSync('dist/robots.txt', `User-agent: *\nAllow: /\nSitemap: ${origin}${base}sitemap.xml\n`)
console.log(`Verified ${pages.size} pages, ${features.size} features, ${locales.length} locales and ${fragments.length} fragments`)
