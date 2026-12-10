import { test, expect } from '@playwright/test'

test.describe('Service worker / offline', () => {
  test('registers the service worker on load', async ({ page }) => {
    await page.goto('/')
    const registered = await page.evaluate(async () => {
      if (!('serviceWorker' in navigator)) return false
      const reg = await navigator.serviceWorker.ready
      return !!reg.active
    })
    expect(registered).toBe(true)
  })

  test('the app still loads from cache when offline after first visit', async ({ page, context, browserName }) => {
    // WebKit's offline emulation doesn't interact reliably with service
    // workers across a reload (internal error), a known Playwright/WebKit
    // limitation rather than an app bug.
    test.skip(browserName === 'webkit', 'WebKit offline + service worker reload is unreliable under Playwright')
    await page.goto('/')
    await page.evaluate(async () => {
      const reg = await navigator.serviceWorker.ready
      return reg.active
    })
    // Give the install/activate + cache.addAll a moment to settle.
    await page.waitForTimeout(300)

    await context.setOffline(true)
    await page.reload()
    await expect(page.locator('#ruler')).toBeVisible()
    await context.setOffline(false)
  })
})
