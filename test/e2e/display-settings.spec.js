import { test, expect } from '@playwright/test'

test.beforeEach(async ({ page }) => {
  await page.goto('/')
  await page.locator('#toggle-panel').click()
})

test.describe('Display settings', () => {
  test('dark mode toggle flips body class and ruler.darkMode', async ({ page }) => {
    await expect(page.locator('body')).not.toHaveClass(/dark/)
    await page.locator('#dark-mode').click()
    await expect(page.locator('body')).toHaveClass(/dark/)
    const darkMode = await page.evaluate(() => window.app.ruler.darkMode)
    expect(darkMode).toBe(true)
  })

  test('off-center toggle shifts the ruler center', async ({ page }) => {
    const before = await page.evaluate(() => ({ cx: window.app.ruler.cx, cy: window.app.ruler.cy }))
    await page.locator('#off-center').click()
    const after = await page.evaluate(() => ({ cx: window.app.ruler.cx, cy: window.app.ruler.cy }))
    expect(after).not.toEqual(before)
  })

  test('min tick angle slider updates the ruler and re-renders', async ({ page }) => {
    const slider = page.locator('#min-tick-angle')
    await slider.fill('5')
    await slider.dispatchEvent('input')
    const minTickAngle = await page.evaluate(() => window.app.ruler.minTickAngle)
    expect(minTickAngle).toBe(5)
    await expect(page.locator('#min-tick-angle-val')).toHaveText('5')
  })

  test('flat mode toggle switches the renderer from CircularRuler to FlatRuler', async ({ page }) => {
    const classBefore = await page.evaluate(() => window.app.ruler.constructor.name)
    expect(classBefore).toBe('CircularRuler')
    await page.locator('#flat-mode').click()
    const classAfter = await page.evaluate(() => window.app.ruler.constructor.name)
    expect(classAfter).toBe('FlatRuler')
    // Flat ruler carries over cursor/rotation state from the circular one
    await page.locator('#flat-mode').click()
    const classReverted = await page.evaluate(() => window.app.ruler.constructor.name)
    expect(classReverted).toBe('CircularRuler')
  })

  test('flat mode renders horizontal bands with a positive bandWidth', async ({ page }) => {
    await page.locator('#flat-mode').click()
    const bandWidth = await page.evaluate(() => window.app.ruler.bandWidth)
    expect(bandWidth).toBeGreaterThan(0)
  })
})

test('resizing the viewport relayouts the ruler', async ({ page }) => {
  await page.goto('/')
  await page.waitForFunction(() => window.app && window.app.ruler.outerRadius > 0)
  const before = await page.evaluate(() => window.app.ruler.outerRadius)
  await page.setViewportSize({ width: 500, height: 900 })
  await page.waitForFunction((prev) => window.app.ruler.outerRadius !== prev, before)
  const after = await page.evaluate(() => window.app.ruler.outerRadius)
  expect(after).not.toBe(before)
})
