import { test, expect } from '@playwright/test'

test.beforeEach(async ({ page }) => {
  await page.goto('/')
  await page.locator('#toggle-panel').click()
})

test.describe('Ring management', () => {
  test('adding a ring inserts a new configurable ring', async ({ page }) => {
    await expect(page.locator('.circle-item')).toHaveCount(2)
    await page.locator('#add-ring').click()
    await expect(page.locator('.circle-item')).toHaveCount(3)
  })

  test('removing a ring deletes it from the list', async ({ page }) => {
    await page.locator('#add-ring').click()
    await expect(page.locator('.circle-item')).toHaveCount(3)
    await page.locator('.circle-item-remove').first().click()
    await expect(page.locator('.circle-item')).toHaveCount(2)
  })

  test('toggling the rotatable switch flips the ring state', async ({ page }) => {
    const toggle = page.locator('.toggle-switch[data-ring-index="1"]')
    const activeBefore = await toggle.evaluate(el => el.classList.contains('active'))
    await toggle.click()
    const activeAfter = await toggle.evaluate(el => el.classList.contains('active'))
    expect(activeAfter).toBe(!activeBefore)
  })

  test('assigning a scale to a ring slot updates the config', async ({ page }) => {
    await page.locator('#add-ring').click()
    // D's natural side is 'outer', so no inner/outer swap is triggered.
    const select = page.locator('.ring-slot-select[data-ring="0"][data-side="outer"]')
    await select.selectOption('D')
    const label = await page.evaluate(() => window.app.config[0].outer && window.app.config[0].outer.label)
    expect(label).toBe('D')
  })

  test('assigning a scale to the wrong side swaps it for its counterpart', async ({ page }) => {
    // C is conventionally an inner-side scale; assigning it to "outer" should swap to D.
    await page.locator('#add-ring').click()
    const select = page.locator('.ring-slot-select[data-ring="0"][data-side="outer"]')
    await select.selectOption('C')
    const label = await page.evaluate(() => window.app.config[0].outer && window.app.config[0].outer.label)
    expect(label).toBe('D')
  })
})

test.describe('Custom scale editor', () => {
  test('adding a valid custom scale appends it to the scale list', async ({ page }) => {
    const countBefore = await page.locator('.scale-item').count()
    await page.fill('#scale-label', 'Test1')
    await page.fill('#scale-formula', 'Math.log10(x)')
    await page.fill('#scale-min', '1')
    await page.fill('#scale-max', '10')
    await page.locator('#add-scale').click()
    await expect(page.locator('.scale-item')).toHaveCount(countBefore + 1)
    await expect(page.locator('.scale-item', { hasText: 'Test1' })).toBeVisible()
  })

  test('rejects a scale missing label or formula', async ({ page }) => {
    page.once('dialog', dialog => dialog.accept())
    const countBefore = await page.locator('.scale-item').count()
    await page.fill('#scale-min', '1')
    await page.fill('#scale-max', '10')
    await page.locator('#add-scale').click()
    await expect(page.locator('.scale-item')).toHaveCount(countBefore)
  })

  test('rejects a scale whose max is not greater than min', async ({ page }) => {
    page.once('dialog', dialog => dialog.accept())
    const countBefore = await page.locator('.scale-item').count()
    await page.fill('#scale-label', 'Bad')
    await page.fill('#scale-formula', 'x')
    await page.fill('#scale-min', '10')
    await page.fill('#scale-max', '1')
    await page.locator('#add-scale').click()
    await expect(page.locator('.scale-item')).toHaveCount(countBefore)
  })

  test('rejects a scale with a broken formula and surfaces the error', async ({ page }) => {
    let dialogMessage = ''
    page.once('dialog', dialog => { dialogMessage = dialog.message(); dialog.accept() })
    await page.fill('#scale-label', 'Broken')
    await page.fill('#scale-formula', 'not valid js(')
    await page.fill('#scale-min', '1')
    await page.fill('#scale-max', '10')
    await page.locator('#add-scale').click()
    expect(dialogMessage).toMatch(/Scale error/)
    await expect(page.locator('.scale-item', { hasText: 'Broken' })).toHaveCount(0)
  })

  test('editing an existing custom scale updates it in place', async ({ page }) => {
    await page.fill('#scale-label', 'Editable')
    await page.fill('#scale-formula', 'x')
    await page.fill('#scale-min', '0')
    await page.fill('#scale-max', '1')
    await page.locator('#add-scale').click()

    const item = page.locator('.scale-item', { hasText: 'Editable' })
    await item.locator('button[title="Edit scale"]').click()
    await expect(page.locator('#scale-label')).toHaveValue('Editable')
    await page.fill('#scale-formula', 'x * 2')
    await page.locator('#add-scale').click()

    const formulaText = await page.locator('.scale-item', { hasText: 'Editable' }).locator('.formula').textContent()
    expect(formulaText).toBe('x * 2')
    await expect(page.locator('.scale-item', { hasText: 'Editable' })).toHaveCount(1)
  })

  test('deleting a custom scale removes it from the list', async ({ page }) => {
    await page.fill('#scale-label', 'ToDelete')
    await page.fill('#scale-formula', 'x')
    await page.fill('#scale-min', '0')
    await page.fill('#scale-max', '1')
    await page.locator('#add-scale').click()
    const item = page.locator('.scale-item', { hasText: 'ToDelete' })
    await expect(item).toBeVisible()
    await item.locator('button[title="Delete scale"]').click()
    await expect(page.locator('.scale-item', { hasText: 'ToDelete' })).toHaveCount(0)
  })

  test('built-in scales have no edit/delete controls', async ({ page }) => {
    const dScale = page.locator('.scale-item', { hasText: 'D' }).first()
    await expect(dScale.locator('button[title="Edit scale"]')).toHaveCount(0)
    await expect(dScale.locator('button[title="Delete scale"]')).toHaveCount(0)
  })
})

test.describe('Import / Export', () => {
  test('export produces JSON containing all scales', async ({ page }) => {
    await page.locator('#export-scales').click()
    const value = await page.locator('#io-textarea').inputValue()
    const data = JSON.parse(value)
    expect(Array.isArray(data)).toBe(true)
    expect(data.some(s => s.label === 'D')).toBe(true)
  })

  test('import replaces custom scales with the provided set', async ({ page }) => {
    const payload = JSON.stringify([{ label: 'Imported', formula: 'x', range: [0, 1], color: '#123456' }])
    await page.fill('#io-textarea', payload)
    await page.locator('#import-scales').click()
    await expect(page.locator('.scale-item', { hasText: 'Imported' })).toBeVisible()
  })

  test('import rejects invalid JSON', async ({ page }) => {
    let dialogMessage = ''
    page.once('dialog', dialog => { dialogMessage = dialog.message(); dialog.accept() })
    await page.fill('#io-textarea', '{not valid json')
    await page.locator('#import-scales').click()
    expect(dialogMessage).toMatch(/Invalid JSON/)
  })

  test('import rejects a non-array payload', async ({ page }) => {
    let dialogMessage = ''
    page.once('dialog', dialog => { dialogMessage = dialog.message(); dialog.accept() })
    await page.fill('#io-textarea', '{"label":"x"}')
    await page.locator('#import-scales').click()
    expect(dialogMessage).toMatch(/array/)
  })
})
