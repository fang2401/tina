import { test, expect } from '@playwright/test'
import release from '../data/release.json' with { type: 'json' }
import catalog from '../data/catalog.json' with { type: 'json' }

test('macOS desktop loads cleanly with zero third-party requests and valid download link', async ({
  page,
}) => {
  const external: string[] = []
  page.on('request', (req) => {
    if (new URL(req.url()).hostname !== '127.0.0.1') external.push(req.url())
  })
  await page.goto('./')
  await expect(page.locator('.mac-screen')).toBeVisible()
  await expect(page.locator('.mac-menubar')).toBeVisible()
  await expect(page.locator('.mac-dock')).toBeVisible()

  // Toggle menu bar organizer collapse/expand
  const organizerBtn = page.locator('.mac-menubar-right button[aria-label="菜单栏整理"]')
  const extraIcons = page.locator('.mac-mb-extra')
  await expect(extraIcons).toHaveAttribute('data-collapsed', 'false')
  await organizerBtn.click()
  await expect(extraIcons).toHaveAttribute('data-collapsed', 'true')
  await organizerBtn.click()
  await expect(extraIcons).toHaveAttribute('data-collapsed', 'false')

  // Verify download link points to release DMG or GitHub releases
  const downloadHref = await page.locator('.mac-desk-icon[href]').first().getAttribute('href')
  expect([release.href, 'https://github.com/zbl-jerry/tina/releases']).toContain(downloadHref)
  expect(external).toEqual([])
})

test('search, group intersection, reset and deep link on features page', async ({ page }) => {
  await page.goto('features/')
  await expect(page.locator('[data-entry]')).toHaveCount(catalog.features.length)
  await page.getByRole('searchbox').fill('窗口组')
  await expect(page.locator('#switcher')).toBeVisible()
  await page.locator('#group').selectOption('sound')
  await expect(page.locator('output')).toHaveText('没有匹配的结果')
  await page.getByRole('button', { name: '重置' }).click()
  await expect(page.locator('#switcher')).toBeVisible()
  await page.getByRole('searchbox').fill('captions')
  await expect(page.locator('#captions')).toBeVisible()
  await page.goto('features/#switcher')
  await expect(page.locator('#switcher')).toBeVisible()
})

test('locale switcher navigates between zh-Hans and en-US desktop', async ({ page }) => {
  await page.goto('./')
  await expect(page.locator('.mac-screen')).toBeVisible()
  await page.locator('.mac-menubar-right button[aria-label="语言"]').click()
  await page.locator('.mac-menu-dropdown a', { hasText: 'English' }).click()
  await expect(page).toHaveURL(/\/en\/$/)
  await expect(page.locator('.mac-screen')).toBeVisible()
  await expect(page.locator('.mac-menubar-left')).toContainText('Finder')
})

test('script-free docs, download and semantic fallback remain intact', async ({
  browser,
  baseURL,
}) => {
  const ctx = await browser.newContext({ javaScriptEnabled: false, baseURL })
  const page = await ctx.newPage()
  await page.goto('./')
  await expect(page.locator('#download a').first()).toHaveAttribute('href', /.+/)
  await page.goto('guide/live-captions/')
  await expect(page.locator('#bilingual')).toContainText('macOS 15')
  await page.goto('playground/')
  await expect(page.locator('#mixer')).toBeAttached()
  await ctx.close()
})

test('mobile pages and desktop fit narrow 320px screens without horizontal overflow', async ({
  page,
}) => {
  for (const path of [
    './',
    'de/',
    'en/guide/',
    'features/',
    'privacy/',
    'changelog/',
    'guide/live-captions/',
    'playground/',
  ]) {
    await page.setViewportSize({ width: 320, height: 770 })
    await page.goto(path)
    if (path === './' || path === 'playground/') {
      await expect(page.locator('.mac-screen')).toBeVisible()
    }
    expect(await page.evaluate(() => document.documentElement.scrollWidth), path).toBeLessThanOrEqual(
      320,
    )
  }
})
