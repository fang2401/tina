import { defineConfig } from 'astro/config'
import react from '@astrojs/react'

const isCloudflare = Boolean(process.env.CF_PAGES)
const site =
  process.env.SITE_ORIGIN ||
  process.env.CF_PAGES_URL ||
  'https://zbl-jerry.github.io'
const base =
  process.env.SITE_BASE ?? (isCloudflare ? '/' : '/tina')

export default defineConfig({
  site,
  base,
  trailingSlash: 'always',
  integrations: [react()],
  devToolbar: { enabled: false },
})
