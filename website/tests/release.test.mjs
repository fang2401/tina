import test from 'node:test'
import assert from 'node:assert/strict'
import { download, checkLatest, WithdrawnRelease } from '../scripts/release.mjs'
import snapshot from '../data/release.json' with { type: 'json' }

const asset = { name: snapshot.assetName, size: 100, state: 'uploaded', browser_download_url: snapshot.href }
const release = {
  tag_name: snapshot.tag, html_url: snapshot.releaseURL, draft: false, prerelease: false,
  published_at: '2026-12-13T04:00:00Z', assets: [asset]
}
const fixture = (changes = {}, sha = snapshot.sourceCommit) => async path => {
  if (path.startsWith('git/ref/tags/')) return { object: { type: 'tag', sha: 'a'.repeat(40) } }
  if (path === 'git/tags/' + 'a'.repeat(40)) return { object: { type: 'commit', sha } }
  if (path === 'releases/tags/' + snapshot.tag || path === 'releases/latest') return { ...release, ...changes }
  throw Error(path)
}

test('resolves annotated tag to the exact published commit', async () => {
  assert.equal(await download(snapshot, fixture()), snapshot.href)
  assert.equal((await checkLatest(snapshot, fixture())).changed, false)
})

test('rejects tampering, withdrawal and moved tags', async () => {
  await assert.rejects(download({ ...snapshot, href: 'https://example.com' }, fixture()), /Invalid/)
  await assert.rejects(download(snapshot, fixture({}, 'f'.repeat(40))), /moved/)
  for (const change of [{ draft: true }, { prerelease: true }, { published_at: null }, { tag_name: 'v1.0.0' }]) {
    await assert.rejects(download(snapshot, fixture(change)), /published/)
  }
})

test('unavailable, empty, duplicate and foreign assets all disable direct links', async () => {
  for (const assets of [[], [asset, asset], [{ ...asset, state: 'open' }], [{ ...asset, size: 0 }],
    [{ ...asset, browser_download_url: snapshot.href + '?other=true' }]]) {
    assert.equal(await download(snapshot, fixture({ assets })), null)
  }
})

test('retry transient failure once; missing release is fatal', async t => {
  const mock = t.mock.method(globalThis, 'fetch', async () => new Response('', { status: 429 }))
  assert.equal(await download(snapshot), null)
  assert.equal(mock.mock.callCount(), 2)
  mock.mock.mockImplementation(async () => new Response('', { status: 404 }))
  await assert.rejects(download(snapshot), /404/)
})

test('discover a healthy replacement even if the previous release was withdrawn', async () => {
  const tag = 'v999.0.0'
  const name = 'Tina-999.0.0.dmg'
  const candidate = async path => {
    if (path === 'releases/latest' || path === 'releases/tags/' + tag) return {
      ...release, tag_name: tag, html_url: snapshot.releaseURL.replace(snapshot.tag, tag),
      assets: [{ ...asset, name, browser_download_url: 'https://github.com/zbl-jerry/tina/releases/download/' + tag + '/' + name }]
    }
    if (path === 'git/ref/tags/' + tag) return { object: { type: 'commit', sha: 'b'.repeat(40) } }
    throw new WithdrawnRelease('Old release withdrawn')
  }
  const result = await checkLatest(snapshot, candidate)
  const moved = fixture({}, 'd'.repeat(40))
  await assert.rejects(checkLatest(snapshot, path =>
    path.includes(snapshot.tag) || path.startsWith('git/tags/') ? moved(path) : candidate(path)
  ), /moved/)
  assert.deepEqual(result, { latest_tag: tag, latest_sha: 'b'.repeat(40), changed: true })
})

test('a missing current asset still stops a same-version refresh', async () => {
  await assert.rejects(checkLatest(snapshot, fixture({assets: []})), /Pinned DMG unavailable/)
})
