import { appendFileSync, mkdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs'

const repo = 'zbl-jerry/tina'
const releases = `https://github.com/${repo}/releases`
const validTag = /^v\d+\.\d+\.\d+$/
const validSha = /^[0-9a-f]{40}$/

class TemporaryFailure extends Error {}
export class WithdrawnRelease extends Error {}

async function github(path) {
  const headers = { Accept: 'application/vnd.github+json' }
  if (process.env.GITHUB_TOKEN) headers.Authorization = `Bearer ${process.env.GITHUB_TOKEN}`
  for (let attempt = 0; attempt < 2; attempt++) {
    const response = await fetch(`https://api.github.com/repos/${repo}/${path}`, {
      headers, signal: AbortSignal.timeout(5000), redirect: 'manual'
    }).catch(() => null)
    if (response?.ok) return response.json()
    if (response?.status === 404 && path.startsWith('releases/tags/')) {
      throw new WithdrawnRelease(`GitHub release missing: ${path} (HTTP 404)`)
    }
    if (response && response.status < 500 && ![403, 429].includes(response.status)) {
      throw Error(`GitHub rejected ${path} (HTTP ${response.status})`)
    }
  }
  throw new TemporaryFailure(`GitHub temporarily unavailable for ${path}`)
}

async function resolveTag(tag, request) {
  let { object } = await request(`git/ref/tags/${tag}`)
  for (let i = 0; i < 8 && object?.type === 'tag'; i++) {
    if (!validSha.test(object.sha)) throw Error('Invalid annotated tag SHA')
    ;({ object } = await request(`git/tags/${object.sha}`))
  }
  if (object?.type !== 'commit' || !validSha.test(object.sha)) throw Error('Tag has no valid commit')
  return object.sha
}

function assertPublished(release, tag) {
  if (!validTag.test(tag) || release.tag_name !== tag || release.draft !== false ||
      release.prerelease !== false || !release.published_at || release.html_url !== `${releases}/tag/${tag}`) {
    throw Error(`Expected a published stable Tina release for ${tag}`)
  }
}

export async function download(snapshot, request = github) {
  const { tag, version, assetName, sourceCommit, releaseURL, href } = snapshot
  if (snapshot.schemaVersion !== 1 || !validTag.test(tag) || tag !== 'v' + version ||
      !validSha.test(sourceCommit) || assetName !== `Tina-${version}.dmg` ||
      releaseURL !== `${releases}/tag/${tag}` || href !== `${releases}/download/${tag}/${assetName}`) {
    throw Error('Invalid release snapshot')
  }
  try {
    const release = await request(`releases/tags/${tag}`)
    assertPublished(release, tag)
    if (await resolveTag(tag, request) !== sourceCommit) throw Error(`Tag ${tag} has moved`)
    const matches = release.assets?.filter(asset => asset.name === assetName) ?? []
    const asset = matches[0]
    return matches.length === 1 && asset.state === 'uploaded' && asset.size > 0 &&
      asset.browser_download_url === href ? href : null
  } catch (error) {
    if (error instanceof TemporaryFailure) return null
    throw error
  }
}

export async function checkLatest(snapshot, request = github) {
  const latest = await request('releases/latest')
  const tag = latest.tag_name
  assertPublished(latest, tag)
  const sha = await resolveTag(tag, request)
  if (tag === snapshot.tag && sha !== snapshot.sourceCommit) throw Error('Latest tag moved')
  if (tag.localeCompare(snapshot.tag, 'en', { numeric: true }) < 0) throw Error('Latest tag is older than snapshot')
  if (tag === snapshot.tag) {
    if (!await download(snapshot, request)) throw Error('Pinned DMG unavailable')
  } else {
    const version = tag.slice(1)
    const assetName = `Tina-${version}.dmg`
    const candidate = {
      schemaVersion: 1, tag, version, assetName, sourceCommit: sha,
      releaseURL: latest.html_url, href: `${releases}/download/${tag}/${assetName}`
    }
    if (!await download(candidate, request)) throw Error('Candidate DMG unavailable')
    // A withdrawn old build must not prevent recovery to a verified replacement.
    try {
      if (!await download(snapshot, request)) console.warn('::warning::Pinned DMG unavailable. Check current site.')
    } catch (error) {
      if (!(error instanceof WithdrawnRelease)) throw error
      console.warn('::warning::' + error.message + '. Disable stale downloads.')
    }
  }
  return { latest_tag: tag, latest_sha: sha, changed: tag !== snapshot.tag }
}

if (import.meta.main) {
  const output = new URL('../.astro/download.json', import.meta.url)
  const mode = process.argv[2]
  if (mode !== '--check-latest') rmSync(output, { force: true })
  const snapshot = JSON.parse(readFileSync(new URL('../data/release.json', import.meta.url), 'utf8'))
  if (mode === '--check-latest') {
    const result = await checkLatest(snapshot)
    console.log(JSON.stringify(result))
    if (process.env.GITHUB_OUTPUT) {
      for (const [key, value] of Object.entries(result)) {
        appendFileSync(process.env.GITHUB_OUTPUT, `${key}=${value}\n`)
      }
    }
  } else {
    if (mode && mode !== '--releases-only') throw Error('Use --check-latest or --releases-only')
    const href = mode === '--releases-only' ? null : await download(snapshot)
    if (!href) console.warn('::warning::Direct download disabled. Linking to GitHub Releases.')
    mkdirSync(new URL('.', output), { recursive: true })
    writeFileSync(output, JSON.stringify({ href }) + '\n')
    console.log(href || releases)
  }
}
