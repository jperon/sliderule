import { test, expect } from '@playwright/test'

test.describe('named presets', () => {
  test('save, load, survive reload and delete', async ({ page }) => {
    await page.goto('/')
    await page.waitForFunction(() => window.app && window.app.ruler)
    await page.locator('#toggle-panel').click()

    // Save the current state as "essai" in radians + flat mode.
    await page.selectOption('#angle-unit', 'rad')
    await page.locator('#flat-mode').click()
    await expect(page.locator('#flat-mode')).toHaveClass(/active/)
    await page.fill('#preset-name', 'essai')
    await page.locator('#save-preset').click()

    const item = page.locator('.preset-item', { hasText: 'essai' })
    await expect(item).toBeVisible()
    const stored = await page.evaluate(() => JSON.parse(localStorage.getItem('slide-rule-presets')))
    expect(Object.keys(stored)).toEqual(['essai'])
    expect(stored.essai.angleUnit).toBe('rad')
    expect(stored.essai.flatMode).toBe(true)

    // Return to degrees + circular, then load the preset back.
    await page.selectOption('#angle-unit', 'deg')
    await page.locator('#flat-mode').click()
    expect(await page.evaluate(() => window.app.angleUnit)).toBe('deg')
    expect(await page.evaluate(() => window.app.ruler.constructor.name)).toBe('CircularRuler')

    await item.getByRole('button', { name: 'Load' }).click()
    expect(await page.evaluate(() => window.app.angleUnit)).toBe('rad')
    expect(await page.evaluate(() => window.app.flatMode)).toBe(true)
    expect(await page.evaluate(() => window.app.ruler.constructor.name)).toBe('FlatRuler')
    await expect(page.locator('#angle-unit')).toHaveValue('rad')
    await expect(page.locator('#flat-mode')).toHaveClass(/active/)

    // The preset is still listed after a reload.
    await page.reload()
    await page.waitForFunction(() => window.app && window.app.ruler)
    await page.locator('#toggle-panel').click()
    await expect(page.locator('.preset-item', { hasText: 'essai' })).toBeVisible()

    // Delete asks for confirmation and removes it.
    page.on('dialog', (dialog) => dialog.accept())
    await page.locator('.preset-item', { hasText: 'essai' }).getByTitle('Delete preset').click()
    await expect(page.locator('.preset-item', { hasText: 'essai' })).toHaveCount(0)
    const after = await page.evaluate(() => localStorage.getItem('slide-rule-presets'))
    expect(JSON.parse(after)).toEqual({})
  })
})
