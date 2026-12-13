import {test, expect} from '@playwright/test'
import release from '../data/release.json' with {type:'json'}
import catalog from '../data/catalog.json' with {type:'json'}

test('menu bar and mix preview work without a third-party request',async({page})=>{
  const external:string[]=[]
  page.on('request',req=>{if(new URL(req.url()).hostname!=='127.0.0.1') external.push(req.url())})
  await page.goto('./')
  const expand=page.locator('[aria-controls=extra]')
  await expand.click()
  await expect(page.locator('#extra')).toBeHidden()
  await expand.click()
  await expect(page.locator('#extra')).toBeVisible()
  await page.getByRole('slider',{name:'Music'}).press('ArrowRight')
  await expect(page.locator('.mix-line output').first()).toHaveText('43%')
  expect(external).toEqual([])
  expect([release.href,'https://github.com/zbl-jerry/tina/releases']).toContain(await page.locator('[data-download]').getAttribute('href'))
})
test('search, group intersection, reset and deep link',async({page})=>{
  await page.goto('features/')
  await expect(page.locator('[data-entry]')).toHaveCount(catalog.features.length)
  await page.getByRole('searchbox').fill('窗口组')
  await expect(page.locator('#switcher')).toBeVisible()
  await page.locator('#group').selectOption('sound')
  await expect(page.locator('output')).toHaveText('没有匹配的结果')
  await page.getByRole('button',{name:'重置'}).click()
  await expect(page.locator('#switcher')).toBeVisible()
  await page.getByRole('searchbox').fill('captions')
  await expect(page.locator('#captions')).toBeVisible()
  await page.goto('features/#switcher')
  await expect(page.locator('#switcher')).toBeVisible()
})
test('guide passes the active step to the desktop and locale switch',async({page})=>{
  await page.goto('guide/live-captions/#bilingual')
  await page.locator('#bilingual a.follow').click()
  await expect(page.locator('.desktop-ready .td-guide')).toBeVisible()
  await expect(page.locator('.desktop-ready .td-captions')).toBeVisible()
  await page.locator('.languages summary').click()
  await page.locator('.languages [lang="en-US"]').click()
  await expect(page).toHaveURL(/en\/playground\/\?guide=live-captions&step=bilingual#captions$/)
  await expect(page.locator('.desktop-ready .td-guide')).toBeVisible()
})
test('script-free docs, download and demo alternative',async({browser,baseURL})=>{
  const ctx=await browser.newContext({javaScriptEnabled:false,baseURL})
  const page=await ctx.newPage()
  await page.goto('./')
  await expect(page.locator('[data-download]')).toBeVisible()
  await page.goto('guide/live-captions/')
  await expect(page.locator('#bilingual')).toContainText('macOS 15')
  await page.goto('playground/')
  await expect(page.locator('#mixer')).toBeVisible()
  await ctx.close()
})
test('mobile pages and long labels fit narrow screens',async({page})=>{
  for(const path of ['./','de/','en/guide/','features/','privacy/','changelog/','guide/live-captions/','playground/']){
    await page.setViewportSize({width:320,height:770})
    await page.goto(path)
    if(path==='playground/')await expect(page.locator('.desktop-ready')).toBeVisible()
    expect(await page.evaluate(()=>document.documentElement.scrollWidth),path).toBeLessThanOrEqual(320)
  }
})
