import { expect, test } from '@playwright/test'
import { createWorld, step } from '../../packages/engine/simulation'
import { getSnapshot } from '../../packages/protocol/game-save'

test('imports a Node-origin 800-quarter snapshot on the actual browser engine', async ({ page }) => {
  const world = createWorld()
  for (let q = 0; q < 800; q++) step(world)
  const expected = world.history.at(-1)!.summary.total_pop.toLocaleString('en-US')
  const packet = Buffer.from(JSON.stringify(getSnapshot(world)))
  await page.goto('/')
  await expect(page.getByTestId('quarter')).toHaveText('0')
  await page.getByRole('button', { name: '世界存档' }).click()
  await page.getByTestId('import-save').setInputFiles({ name: 'node-q800.json', mimeType: 'application/json', buffer: packet })
  await expect(page.getByTestId('quarter')).toHaveText('800', { timeout: 30_000 })
  await expect(page.getByTestId('world-population')).toHaveText(expected)
  await expect(page.getByRole('status').filter({ hasText: '已验证并导入世界' })).toBeVisible({ timeout: 30_000 })
})
