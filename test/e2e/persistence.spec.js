import { test, expect } from '@playwright/test'

test.describe('localStorage persistence', () => {
  test('dark mode and flat mode survive a reload', async ({ page }) => {
    await page.goto('/')
    await page.locator('#toggle-panel').click()
    await page.locator('#dark-mode').click()
    await page.locator('#flat-mode').click()

    await page.reload()
    await page.waitForFunction(() => window.app && window.app.ruler)

    const darkMode = await page.evaluate(() => window.app.ruler.darkMode)
    const rulerClass = await page.evaluate(() => window.app.ruler.constructor.name)
    expect(darkMode).toBe(true)
    expect(rulerClass).toBe('FlatRuler')
  })

  test('ring rotation survives a reload', async ({ page }) => {
    await page.goto('/')
    await page.waitForFunction(() => window.app && window.app.ruler.outerRadius > 0)
    await page.evaluate(() => {
      window.app.config[0].rotation = 42
      window.app.ruler.render()
      window.app._saveState()
    })
    await page.reload()
    await page.waitForFunction(() => window.app && window.app.ruler)
    const rotation = await page.evaluate(() => window.app.config[0].rotation)
    expect(rotation).toBeCloseTo(42, 5)
  })

  test('custom scales survive a reload', async ({ page }) => {
    await page.goto('/')
    await page.locator('#toggle-panel').click()
    await page.fill('#scale-label', 'Persisted')
    await page.fill('#scale-formula', 'x')
    await page.fill('#scale-min', '0')
    await page.fill('#scale-max', '1')
    await page.locator('#add-scale').click()

    await page.reload()
    await page.locator('#toggle-panel').click()
    await expect(page.locator('.scale-item', { hasText: 'Persisted' })).toBeVisible()
  })

  test('reset clears ring config but custom scales/display settings persist independently', async ({ page }) => {
    await page.goto('/')
    await page.locator('#toggle-panel').click()
    await page.locator('#dark-mode').click()
    await page.locator('#close-panel').click()
    await page.locator('#reset').click()
    const darkMode = await page.evaluate(() => window.app.ruler.darkMode)
    expect(darkMode).toBe(true)
    const ringCount = await page.evaluate(() => window.app.config.length)
    expect(ringCount).toBe(2)
  })

  test('a corrupted localStorage value does not crash the app on load', async ({ page }) => {
    await page.goto('/')
    await page.evaluate(() => localStorage.setItem('slide-rule-settings', '{not json'))
    await page.reload()
    await expect(page.locator('#ruler')).toBeVisible()
    await page.waitForFunction(() => window.app && window.app.ruler.outerRadius > 0)
  })
})
