import {defineConfig} from 'astro/config'
import react from '@astrojs/react'
export default defineConfig({
  site: process.env.SITE_ORIGIN || 'https://zbl-jerry.github.io',
  base: process.env.SITE_BASE || '/tina',
  trailingSlash: 'always',
  integrations: [react()],
  devToolbar: {enabled: false},
})
