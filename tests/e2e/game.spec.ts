import { expect, test } from '@playwright/test'

const count = (text: string | null) => Number((text ?? '').replace(/[^\d.]/g, ''))

test('plays through seasons, labor and warehouse construction, crisis, and archived data', async ({ page }, info) => {
  const errors: string[] = []
  page.on('pageerror', error => errors.push(error.message))
  await page.goto('/')
  await expect(page.getByRole('heading', { name: '河湾', exact: true })).toBeVisible()
  await expect(page.getByTestId('world-population')).toHaveText('1,200')
  await page.getByRole('button', { name: '新世界', exact: true }).click()
  await page.getByLabel('世界种子', { exact: true }).fill('18446744073709551615')
  await page.getByRole('button', { name: '开辟世界' }).click()
  await expect(page.getByTestId('world-seed')).toHaveText('18446744073709551615')
  await page.getByRole('button', { name: '放大地图' }).click()
  await expect(page.getByTestId('map-zoom')).toHaveText('125%')
  await page.getByRole('button', { name: /S4.*山麓/ }).click()
  await expect(page.getByRole('heading', { name: '山麓', exact: true })).toBeVisible()
  await page.getByRole('button', { name: '劳动与建设' }).click()
  await page.getByRole('button', { name: '优先建设' }).click()
  await page.getByRole('button', { name: '提交劳动配置' }).click()
  await page.getByRole('button', { name: '申请扩建粮仓' }).click()
  await expect(page.getByText('待执行 2 项')).toBeVisible()
  await page.getByRole('button', { name: '下一季度' }).click()
  await expect(page.getByTestId('quarter')).toHaveText('1')
  await expect(page.getByTestId('build-receipt')).toContainText('吨')
  await page.getByRole('button', { name: '公共议事' }).click()
  await page.getByRole('button', { name: '关闭公共储备' }).click()
  await page.getByRole('button', { name: '留档' }).click()
  await page.getByRole('button', { name: '施加一季干旱' }).click()
  await page.getByRole('button', { name: '下一季度' }).click()
  await expect(page.getByTestId('quarter')).toHaveText('2')
  await expect(page.getByTestId('history-events')).toContainText('干旱')
  await page.getByRole('button', { name: '下一季度' }).click()
  await expect(page.getByTestId('quarter')).toHaveText('3')
  await expect(page.getByTestId('history-events')).toContainText('秋收')
  await page.getByRole('button', { name: '聚落总览' }).click()
  await expect(page.getByTestId('age-chart')).toBeVisible()
  await page.screenshot({ path: info.outputPath('world.png'), fullPage: true })
  expect(errors).toEqual([])
})

test('saves while offline, reloads, forks, compares policies, and rejects a bad file', async ({ page, context }, info) => {
  await page.goto('/')
  await expect(page.getByTestId('quarter')).toHaveText('0')
  await page.getByRole('button', { name: '推进十年' }).click()
  await expect(page.getByTestId('quarter')).toHaveText('40')
  const mainPop = count(await page.getByTestId('world-population').textContent())
  await context.setOffline(true)
  await page.getByRole('button', { name: '立即保存' }).click()
  await expect(page.getByRole('status').filter({ hasText: '已保存' })).toBeVisible()
  await context.setOffline(false)
  await page.reload()
  await expect(page.getByTestId('quarter')).toHaveText('40')
  expect(count(await page.getByTestId('world-population').textContent())).toBe(mainPop)
  await page.getByRole('button', { name: '社会实验室' }).click()
  await page.getByRole('button', { name: '创建历史分叉' }).click()
  await expect(page.getByRole('status').filter({ hasText: '分叉已保存' })).toBeVisible()
  await page.getByRole('button', { name: '运行配对实验' }).click()
  await expect(page.getByTestId('lab-result')).toContainText('同种子')
  await expect(page.getByTestId('quarter')).toHaveText('40')
  await page.screenshot({ path: info.outputPath('laboratory.png'), fullPage: true })
  await page.getByRole('button', { name: '世界存档' }).click()
  await expect(page.getByRole('button', { name: /分叉 · 第 40 季/ })).toBeVisible()
  await page.getByTestId('import-save').setInputFiles({ name: 'bad.json', mimeType: 'application/json', buffer: Buffer.from('{}') })
  await expect(page.getByRole('alert')).toContainText('不受支持')
  await expect(page.getByTestId('quarter')).toHaveText('40')
})

test('refreshes the active slot after autosaving dirty progress before reload', async ({ page }) => {
  await page.goto('/')
  await expect(page.getByTestId('quarter')).toHaveText('0')
  await page.getByRole('button', { name: '立即保存' }).click()
  await expect(page.getByRole('status').filter({ hasText: '已保存' })).toBeVisible()
  await page.getByRole('button', { name: '下一季度' }).click()
  await expect(page.getByTestId('quarter')).toHaveText('1')
  await page.getByRole('button', { name: '世界存档' }).click()
  await page.getByRole('button', { name: /主世界 · 第 0 季/ }).click()
  await expect(page.getByTestId('quarter')).toHaveText('1', { timeout: 2500 })
  await page.getByRole('button', { name: '立即保存' }).click()
  await expect(page.getByRole('status').filter({ hasText: '已保存' })).toBeVisible()
  await expect(page.getByRole('alert')).toHaveCount(0)
})

test('applies a paired reserve experiment after an already queued order', async ({ page }) => {
  await page.goto('/')
  await expect(page.getByTestId('quarter')).toHaveText('0')
  await page.getByRole('button', { name: '公共议事' }).click()
  await page.getByRole('button', { name: '关闭公共储备' }).click()
  await expect(page.getByText('待执行 1 项')).toBeVisible()
  await page.getByRole('button', { name: '社会实验室' }).click()
  await page.getByRole('button', { name: '运行配对实验' }).click()
  await expect(page.getByTestId('lab-result')).toContainText('干预在第 1 季开始时生效')
  await expect(page.getByTestId('quarter')).toHaveText('0')
})

test('two browser tabs keep the latest save and reject a stale revision', async ({ page, context }) => {
  await page.goto('/')
  await expect(page.getByTestId('quarter')).toHaveText('0')
  await page.getByRole('button', { name: '立即保存' }).click()
  await expect(page.getByRole('status').filter({ hasText: '已保存' })).toBeVisible()
  const other = await context.newPage()
  await other.goto('/')
  await expect(other.getByTestId('quarter')).toHaveText('0')
  await page.getByRole('button', { name: '下一季度' }).click()
  await expect(page.getByTestId('quarter')).toHaveText('1')
  await page.getByRole('button', { name: '立即保存' }).click()
  await expect(page.getByRole('status').filter({ hasText: '已保存 · 第 1 季' })).toBeVisible()
  await other.getByRole('button', { name: '立即保存' }).click()
  await expect(other.getByRole('alert')).toContainText('另一窗口已保存该世界')
  await expect(other.getByTestId('quarter')).toHaveText('0')
  await other.getByRole('button', { name: '世界存档' }).click()
  await other.getByRole('button', { name: '另存当前进度' }).click()
  await expect(other.getByRole('status').filter({ hasText: '已另存' })).toBeVisible()
  await other.getByRole('button', { name: '世界存档' }).click()
  await other.getByRole('button', { name: /主世界 · 第 1 季/ }).click()
  await expect(other.getByTestId('quarter')).toHaveText('1')
})

test('runs 500 years in the browser worker and records render timing', async ({ page, browser }, info) => {
  await page.goto('/')
  await expect(page.getByTestId('quarter')).toHaveText('0')
  const firstInteractiveMs = await page.evaluate(() => performance.now())
  const timings = page.evaluate(() => new Promise<number[]>(resolve => {
    const deltas: number[] = []
    let previous = 0
    function sample(stamp: number) {
      if (previous) deltas.push(stamp - previous)
      previous = stamp
      if (deltas.length >= 120) resolve(deltas)
      else requestAnimationFrame(sample)
    }
    requestAnimationFrame(sample)
  }))
  await page.getByRole('combobox', { name: '跨年推进跨度' }).selectOption('500')
  const start = performance.now()
  await page.getByRole('button', { name: '推进 500 年' }).click()
  await expect(page.getByTestId('quarter')).toHaveText('2000', { timeout: 30_000 })
  const advanceMs = performance.now() - start
  await expect(page.getByTestId('world-population')).toHaveText('2,757')
  await expect(page.getByRole('button', { name: '立即保存' })).toBeEnabled({ timeout: 30_000 })
  const samples = (await timings).sort((a, b) => a - b)
  const report = { project: info.project.name, browser: browser.version(), viewport: page.viewportSize(), firstInteractiveMs, advanceMs,
    rafSamples: samples.length, frameP50Ms: samples[59], frameP95Ms: samples[113], maxFrameMs: samples.at(-1) }
  await info.attach('browser-performance', { body: JSON.stringify(report, null, 2), contentType: 'application/json' })
})

test('executes a player order submitted while autosave is waiting for the worker', async ({ page }) => {
  await page.addInitScript(() => {
    const deliver = Worker.prototype.postMessage
    const state = window as Window & { htmSaving?: boolean }
    Worker.prototype.postMessage = function (message, transfer) {
      if (message.request?.kind === 'snapshot' && !state.htmSaving) {
        state.htmSaving = true
        // Delay transport only. The genuine worker and IndexedDB still handle the save.
        setTimeout(() => {
          state.htmSaving = false
          Reflect.apply(deliver, this, transfer ? [message, transfer] : [message])
        }, 1500)
        return
      }
      Reflect.apply(deliver, this, transfer ? [message, transfer] : [message])
    }
  })
  await page.goto('/')
  await expect(page.getByTestId('quarter')).toHaveText('0')
  await page.getByRole('button', { name: '劳动与建设' }).click()
  await page.getByRole('button', { name: '下一季度' }).click()
  await expect(page.getByTestId('quarter')).toHaveText('1')
  await page.waitForFunction(() => (window as Window & { htmSaving?: boolean }).htmSaving === true)
  await page.getByRole('button', { name: '申请扩建粮仓' }).click()
  await expect(page.getByText('待执行 1 项')).toBeVisible()
  await page.getByRole('button', { name: '下一季度' }).click()
  await expect(page.getByTestId('quarter')).toHaveText('2')
})
