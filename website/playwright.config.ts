import { defineConfig } from '@playwright/test'
export default defineConfig({
  testDir: './tests', testMatch: '*.spec.ts', workers: 3, retries: 0,
  use:{baseURL:'http://127.0.0.1:4321/tina/', trace:'retain-on-failure',
       channel:process.env.BROWSER_CHANNEL || undefined},
  webServer:{command:'npm run preview -- --ignore-lock --host 127.0.0.1 --port 4321',url:'http://127.0.0.1:4321/tina/', reuseExistingServer: !process.env.CI}
})
