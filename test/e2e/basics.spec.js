import { test, expect } from '@playwright/test'

test.describe('App boot', () => {
  test('loads and renders the canvas ruler', async ({ page }) => {
    await page.goto('/')
    await expect(page).toHaveTitle('Sliderule')
    const canvas = page.locator('#ruler')
    await expect(canvas).toBeVisible()
    const box = await canvas.boundingBox()
    expect(box.width).toBeGreaterThan(0)
    expect(box.height).toBeGreaterThan(0)
  })

  test('default rings show C and D in the readout title at cursor angle 0', async ({ page }) => {
    await page.goto('/')
    await page.waitForFunction(() => window.app && window.app.ruler)
    const labels = await page.evaluate(() => window.app.ruler.readAtCursor().map(r => r.scale.label).sort())
    expect(labels).toEqual(['C', 'D'])
  })

  test('panel opens and closes via toggle/close buttons', async ({ page }) => {
    await page.goto('/')
    const panel = page.locator('#panel')
    await expect(panel).toHaveClass(/hidden/)
    await page.locator('#toggle-panel').click()
    await expect(panel).not.toHaveClass(/hidden/)
    await page.locator('#close-panel').click()
    await expect(panel).toHaveClass(/hidden/)
  })

  test('reset button restores the default 2-ring configuration', async ({ page }) => {
    await page.goto('/')
    await page.locator('#toggle-panel').click()
    await page.locator('#add-ring').click()
    await expect(page.locator('.circle-item')).toHaveCount(3)
    await page.locator('#close-panel').click()
    await page.locator('#reset').click()
    await page.locator('#toggle-panel').click()
    await expect(page.locator('.circle-item')).toHaveCount(2)
  })
})
