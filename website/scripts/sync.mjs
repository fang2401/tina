// Build an offline review bundle. Only an approved PR may replace the live data.
import { readFileSync, writeFileSync } from 'node:fs'
import { join } from 'node:path'
import { execFileSync } from 'node:child_process'
import { isDeepStrictEqual } from 'node:util'
import { download } from './release.mjs'

const [dir, tag, sourceCommit] = process.argv.slice(2)
if (!dir || !/^v\d+\.\d+\.\d+$/.test(tag) || !/^[a-f\d]{40}$/.test(sourceCommit))
  throw Error('Usage: node scripts/sync.mjs <snapshot-directory> <tag> <commit>')

const active = name => JSON.parse(readFileSync(new URL(`../data/${name}.json`, import.meta.url)))
const candidate = name => JSON.parse(readFileSync(join(dir, name + '.json')))
const catalog = candidate('catalog')
const notes = candidate('notes')
const version = tag.slice(1)
for (const snapshot of [catalog, notes]) {
  if (snapshot.tag !== tag || snapshot.sourceCommit !== sourceCommit || snapshot.schemaVersion !== 1)
    throw Error('Inconsistent export metadata')
}
if (notes.versions[0]?.version !== version) throw Error('Missing release notes')

const plist = execFileSync('git', ['show', sourceCommit + ':Resources/Info.plist'])
function value(key) {
  return execFileSync('plutil', ['-extract', key, 'raw', '-'], { input: plist, encoding: 'utf8' }).trim()
}
if (value('CFBundleShortVersionString') !== version) throw Error('Version mismatch')
const base = 'https://github.com/zbl-jerry/tina/releases'
const assetName = `Tina-${version}.dmg`
const release = {
  schemaVersion: 1, tag, sourceCommit, version,
  build: value('CFBundleVersion'), minimumOS: value('LSMinimumSystemVersion'),
  assetName, releaseURL: `${base}/tag/${tag}`, href: `${base}/download/${tag}/${assetName}`
}
if (!await download(release)) throw Error('No verified release asset')
writeFileSync(join(dir, 'release.json'), JSON.stringify(release, null, 2) + '\n')

const previous = active('catalog')
const changes = []
for (const field of ['features', 'groups', 'presets']) {
  const old = new Map(previous[field].map(row => [row.id, row]))
  for (const row of catalog[field]) {
    const before = old.get(row.id)
    if (!isDeepStrictEqual(before, row)) changes.push(`${field}: ${before ? 'changed' : 'added'} ${row.id}`)
    old.delete(row.id)
  }
  for (const id of old.keys()) changes.push(`${field}: removed ${id}`)
}
if (!isDeepStrictEqual(active('permissions'), candidate('permissions'))) changes.push('Permission text changed')
const known = new Set(active('notes').versions.map(note => note.version))
for (const note of notes.versions) {
  if (known.has(note.version)) continue
  for (const section of note.sections) {
    for (const item of section.items) changes.push(`${note.version} ${section.title['en-US']} — ${item['en-US']}`)
  }
}
const report = [
  `# Review Tina website update from ${previous.tag} to ${tag}`,
  '', `Source commit ${sourceCommit}`, '',
  'Review the release, permission text, affected translations, screenshots, guide steps and demos.',
  'Include these four JSON files in a dev PR with the relevant content and regression checks.', '',
  ...changes.map(line => '- [ ] ' + line), ''
]
writeFileSync(join(dir, 'REVIEW.md'), report.join('\n'))
