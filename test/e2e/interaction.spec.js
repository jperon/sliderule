import { test, expect } from '@playwright/test'

async function rulerGeometry(page) {
  return page.evaluate(() => {
    const r = window.app.ruler
    return { cx: r.cx, cy: r.cy, outerRadius: r.outerRadius, ringWidth: r.ringWidth }
  })
}

test.beforeEach(async ({ page }) => {
  await page.goto('/')
  await page.waitForFunction(() => window.app && window.app.ruler && window.app.ruler.outerRadius > 0)
})

test.describe('Circular ruler pointer interaction', () => {
  test('dragging within the outer (rotatable C) ring rotates it and updates the readout', async ({ page }) => {
    const canvasBox = await page.locator('#ruler').boundingBox()
    const geo = await rulerGeometry(page)
    const originX = canvasBox.x
    const originY = canvasBox.y
    const midRadius = geo.outerRadius - geo.ringWidth / 2

    // Straight up from center (angle 0deg), then drag to the right (angle 90deg)
    const startX = originX + geo.cx
    const startY = originY + geo.cy - midRadius
    const endX = originX + geo.cx + midRadius
    const endY = originY + geo.cy

    await page.mouse.move(startX, startY)
    await page.mouse.down()
    await page.mouse.move(endX, endY, { steps: 5 })
    await page.mouse.up()

    const rotation = await page.evaluate(() => window.app.config[0].rotation)
    expect(rotation).toBeGreaterThan(0)
  })

  test('dragging the empty center hub rotates every ring together', async ({ page }) => {
    const canvasBox = await page.locator('#ruler').boundingBox()
    const geo = await rulerGeometry(page)
    const originX = canvasBox.x
    const originY = canvasBox.y

    await page.mouse.move(originX + geo.cx, originY + geo.cy - 1)
    await page.mouse.down()
    await page.mouse.move(originX + geo.cx + 1, originY + geo.cy - 1, { steps: 5 })
    await page.mouse.up()

    const globalRotation = await page.evaluate(() => window.app.ruler.globalRotation)
    expect(globalRotation).not.toBe(0)
  })

  test('dragging outside all rings moves the cursor and readout values update', async ({ page }) => {
    const canvasBox = await page.locator('#ruler').boundingBox()

    const before = await page.locator('#readout-values').textContent()
    await page.mouse.move(canvasBox.x + 5, canvasBox.y + 5)
    await page.mouse.down()
    await page.mouse.move(canvasBox.x + canvasBox.width - 5, canvasBox.y + canvasBox.height / 2, { steps: 5 })
    await page.mouse.up()
    const after = await page.locator('#readout-values').textContent()

    expect(after).not.toBe(before)
  })

  test('precise mode reduces rotation speed relative to pointer movement', async ({ page }) => {
    const canvasBox = await page.locator('#ruler').boundingBox()
    const geo = await rulerGeometry(page)
    const originX = canvasBox.x
    const originY = canvasBox.y

    await page.locator('#precise-toggle').click()

    await page.mouse.move(originX + geo.cx, originY + geo.cy - 1)
    await page.mouse.down()
    await page.mouse.move(originX + geo.cx + 200, originY + geo.cy - 1, { steps: 5 })
    await page.mouse.up()

    const globalRotation = await page.evaluate(() => window.app.ruler.globalRotation)
    // A large horizontal drag should still translate to a small angle in precise mode.
    expect(Math.min(globalRotation, 360 - globalRotation)).toBeLessThan(15)
  })
})
