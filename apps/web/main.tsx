import { useEffect, useRef, useState, type ReactNode } from 'react'
import { createRoot } from 'react-dom/client'
import { defaultSeed, identity, MAX_QUARTER, population } from '../../packages/engine/model'
import { maxSaveBytes } from '../../packages/protocol/game-save'
import { seedText } from '../../packages/protocol/rng'
import type { Command } from '../../packages/engine/simulation'
import { sites } from '../../packages/world-data/region'
import { createClient } from './worker-client'
import type { LabResult, WorldView } from './messages'
import { listSlots, readSlot, saveSlot, type SlotInfo } from './storage'
import { RegionMap } from './region-map'
import { Archive, ColonyPanel, Laboratory, Timeline, integer, quarterName, tonnes } from './panels'
import './styles.css'

type Tab = 'region' | 'archive' | 'lab' | 'saves'
type SnapshotReply = { raw: string; quarter: number; seed: string; name: string }
const tabs: [Tab, string][] = [['region', '流域'], ['archive', '留档'], ['lab', '社会实验室'], ['saves', '世界存档']]
const activeKey = 'htm.active-world'
const localActive = () => { try { return localStorage.getItem(activeKey) } catch { return null } }
const remember = (id: string) => { try { localStorage.setItem(activeKey, id) } catch { /* IndexedDB remains available independently. */ } }

function download(name: string, raw: string) {
  const url = URL.createObjectURL(new Blob([raw], { type: 'application/json' }))
  const link = document.createElement('a'); link.download = name; link.href = url; link.click()
  setTimeout(() => URL.revokeObjectURL(url), 1000)
}

function SeedDialog({ initial, close, submit, busy }: { initial: string; close: () => void; submit: (value: string) => void; busy: boolean }) {
  const dialog = useRef<HTMLDialogElement>(null)
  const [seed, setSeed] = useState(initial)
  const [error, setError] = useState('')
  useEffect(() => { dialog.current?.showModal() }, [])
  return <dialog ref={dialog} className="seed-dialog" onCancel={close}>
    <form onSubmit={e => {
      e.preventDefault()
      try { submit(seedText(seed.trim())); setError('') }
      catch (err) { setError((err as Error).message) }
    }}>
      <span className="eyebrow">从六个早期聚落开始</span><h2>开辟新世界</h2>
      <label>世界种子 <input autoFocus inputMode="numeric" value={seed} onChange={e => setSeed(e.target.value)} minLength={1} maxLength={20} required /></label>
      <p>种子可以重现同一组气候与人口随机流。</p>
      {error && <p className="crisis" role="alert">{error}</p>}
      <div className="button-row"><button className="action" disabled={busy}>开辟世界</button><button className="ghost" type="button" onClick={close}>取消</button></div>
    </form>
  </dialog>
}

function App() {
  const [client] = useState(createClient)
  const [world, setWorld] = useState<WorldView | null>(null)
  const [viewing, setViewing] = useState<WorldView | null>(null)
  const [selected, select] = useState(101)
  const [tab, setTab] = useState<Tab>('region')
  const [speed, setSpeed] = useState(0)
  const [busy, setBusy] = useState(false)
  const [alert, setAlert] = useState('')
  const [toast, setToast] = useState('')
  const [slots, setSlots] = useState<SlotInfo[]>([])
  const [newDialog, setNewDialog] = useState(false)
  const [experiment, setExperiment] = useState<LabResult | null>(null)
  const [jump, setJump] = useState(10)
  const operation = useRef<Promise<void> | null>(null)
  const playerActions = useRef(0)
  const active = useRef<{ id: string; revision: number; savedAtQuarter: number; dirty: boolean }>({ id: crypto.randomUUID(), revision: 0, savedAtQuarter: 0, dirty: false })
  const announce = (value: string) => { setToast(value); setAlert('') }
  const fail = (error: unknown) => { setAlert(error instanceof Error ? error.message : String(error)); setSpeed(0); setToast('') }
  const refreshSlots = async () => setSlots(await listSlots())
  useEffect(() => {
    let alive = true
    void (async () => {
      try {
        const available = await listSlots()
        if (!alive) return
        setSlots(available)
        const id = localActive()
        if (id && available.some(slot => slot.id === id)) {
          const saved = await readSlot(id)
          const restored = await client.ask<WorldView>({ kind: 'load', raw: saved.raw })
          if (!alive) return
          active.current = { id, revision: saved.revision, savedAtQuarter: saved.quarter, dirty: false }
          setWorld(restored)
          return
        }
      } catch (error) { if (alive) fail(error) }
      try { const next = await client.ask<WorldView>({ kind: 'current' }); if (alive) setWorld(next) }
      catch (error) { if (alive) fail(error) }
    })()
    return () => { alive = false; client.close() }
  }, [client])

  async function perform(action: () => Promise<void>, showBusy = true) {
    if (!showBusy && operation.current) return
    if (showBusy) { playerActions.current++; setBusy(true) }
    // An autosave may already be waiting on the worker. Let player actions
    // wait in order, while background timers skip an occupied slot.
    const next = (operation.current ?? Promise.resolve()).then(async () => {
      try { await action() } catch (error) { fail(error) }
      finally { if (showBusy && --playerActions.current === 0) setBusy(false) }
    })
    operation.current = next
    await next
    if (operation.current === next) operation.current = null
  }
  async function persist() {
    const snapshot = await client.ask<SnapshotReply>({ kind: 'snapshot' })
    const slot = await saveSlot({ ...snapshot, id: active.current.id }, active.current.revision)
    active.current = { id: slot.id, revision: slot.revision, savedAtQuarter: slot.quarter, dirty: false }
    remember(slot.id)
    await refreshSlots()
    return slot
  }
  async function advance(quarters: number) {
    const next = await client.ask<WorldView>({ kind: 'step', count: quarters })
    active.current.dirty = true
    setWorld(next)
    if (next.last?.commands.length) {
      const limited = next.last.commands.filter(receipt => receipt.status === 'limited').length
      announce(`已结算 ${next.last.commands.length} 项指令${limited ? `，其中 ${limited} 项受资源或劳动限制` : ''}。`)
    } else if (toast.startsWith('已登记')) setToast('')
    if (next.quarter - active.current.savedAtQuarter >= 8) await persist()
  }
  useEffect(() => {
    if (!speed || !world || viewing) return
    const timer = setInterval(() => void perform(() => advance(Math.min(speed, MAX_QUARTER - world.quarter)), false), 900)
    return () => clearInterval(timer)
  }, [speed, world?.quarter, viewing])
  useEffect(() => {
    if (!world || speed || !active.current.dirty) return
    const timer = setTimeout(() => void perform(async () => { if (active.current.dirty) await persist() }, false), 2000)
    return () => clearTimeout(timer)
  }, [world, speed])
  function send(command: Command) {
    if (viewing) return
    void perform(async () => {
      const next = await client.ask<WorldView>({ kind: 'command', command })
      active.current.dirty = true
      setWorld(next); announce('已登记，下一季度执行。')
    })
  }
  const switchWorld = async (request: { kind: 'new'; seed: string } | { kind: 'load'; raw: string } | { kind: 'slot'; id: string }) => {
    if (active.current.dirty) await persist()
    const slot = request.kind === 'slot' ? await readSlot(request.id) : undefined
    const next = await client.ask<WorldView>(request.kind === 'slot' ? { kind: 'load', raw: slot!.raw } : request)
    active.current = slot ? { id: slot.id, revision: slot.revision, savedAtQuarter: slot.quarter, dirty: false }
      : { id: crypto.randomUUID(), revision: 0, savedAtQuarter: next.quarter, dirty: true }
    remember(active.current.id)
    setWorld(next); setViewing(null); setExperiment(null); setTab('region'); select(101)
    if (request.kind === 'load' && !slot) await persist()
    return next
  }
  const chooseTab = (next: Tab) => {
    if (next !== 'region') setSpeed(0)
    if (next !== 'archive') setViewing(null)
    setTab(next)
    if (next === 'saves') void refreshSlots().catch(fail)
  }
  function switchWith(action: () => Promise<void>) { setSpeed(0); void perform(action) }
  function renderCall(label: string, action: () => Promise<void>, detail?: ReactNode) {
    return <button className="ghost" disabled={busy || !world} onClick={() => switchWith(action)}>{label}{detail}</button>
  }
  const displayed = viewing ?? world
  const totalPop = displayed?.region.reduce((n, s) => n + population(s.age_quarters), 0) ?? 0
  const totalStock = displayed?.region.reduce((n, s) => n + s.grain_stock_g, 0) ?? 0
  const notLive = busy || Boolean(viewing) || !world || world.quarter >= MAX_QUARTER
  return <>
    <header className="masthead">
      <div className="brand"><span className="seal" aria-hidden="true"><i /></span><div><span>文明纪元</span><small>HUMANITY: TEN MILLENNIA</small></div></div>
      <nav className="top-tabs" aria-label="主导航">{tabs.map(([id, label]) => <button key={id} className={id === tab ? 'nav-active' : ''} aria-current={id === tab ? 'page' : undefined} onClick={() => chooseTab(id)}>{label}</button>)}</nav>
      <div className="mast-actions"><button className="ghost" disabled={busy || !world} onClick={() => { setSpeed(0); setAlert(''); setNewDialog(true) }}>新世界</button>
        <button className="action save-action" disabled={busy || !world} onClick={() => switchWith(async () => { const slot = await persist(); announce(`已保存 · 第 ${slot.quarter} 季`) })}>立即保存</button></div>
    </header>
    <main>
      <div className="hero">
        <div><span className="eyebrow">GAME {identity.game}</span><h1>文明种子</h1></div>
        <div className="hero-right"><strong>{displayed ? quarterName(displayed.quarter) : '正在开启流域'}</strong><span>第 <b data-testid="quarter">{displayed?.quarter ?? '—'}</b> 季 <i>·</i> {viewing ? '历史回放' : displayed?.experiment.label ?? '主世界'}</span></div>
      </div>
      {alert && <div className="notice error" role="alert">{alert}<button aria-label="关闭错误提示" onClick={() => setAlert('')}>×</button></div>}
      {toast && <div className="notice" role="status">{toast}<button aria-label="关闭状态提示" onClick={() => setToast('')}>×</button></div>}
      {!displayed ? <p className="loading" role="status">正在初始化模拟线程和本地存档…</p> : <>
        <section className="command-bar" aria-label="时间控制与流域总量">
          <div className="run-controls">
            <button className="action" disabled={notLive} onClick={() => setSpeed(speed ? 0 : 1)}>{speed ? '暂停' : '继续'}</button>
            <div className="speed-group" aria-label="时间倍速">{[1, 4, 16].map(value => <button key={value} disabled={notLive} aria-pressed={speed === value} onClick={() => setSpeed(value)}>{value}×</button>)}</div>
            <button className="ghost" disabled={notLive} onClick={() => switchWith(() => advance(1))}>下一季度</button>
            <div className="jump-group">
              <button className="ghost" disabled={notLive || world!.quarter + jump * 4 > MAX_QUARTER} onClick={() => switchWith(() => advance(jump * 4))}>{jump === 10 ? '推进十年' : `推进 ${jump} 年`}</button>
              <select aria-label="跨年推进跨度" value={jump} onChange={e => setJump(Number(e.target.value))}>
                {[10, 50, 100, 500].map(years => <option key={years} value={years}>{years} 年</option>)}
              </select>
            </div>
          </div>
          <div className="totals"><div><span>流域人口</span><strong data-testid="world-population">{integer(totalPop)}</strong></div><div><span>谷物存量</span><strong>{tonnes(totalStock)}</strong></div>
            <div className="scarcity" title="由调剂供需计算的无量纲指标"><span>粮食稀缺指数</span><strong>{(displayed.last?.summary.grain_scarcity_index ?? 1).toFixed(2)}</strong></div></div>
        </section>
        <div className="world-layout">
          <aside className="settlements panel" aria-label="六个聚落">
            <header><h2>聚落</h2><span>人口</span></header>
            {sites.map(site => {
              const here = displayed.region.find(s => s.settlement_id === site.id)!
              return <button key={site.id} className={site.id === selected ? 'site active-site' : 'site'} aria-pressed={site.id === selected} onClick={() => select(site.id)}>
                <span className="site-marker" style={{ backgroundColor: site.color }} /><span className="site-text"><small>{site.code}</small><strong>{site.name}</strong></span><span className="site-count">{integer(population(here.age_quarters))}</span>
              </button>
            })}
            <div className="world-seed"><span>世界种子</span><code data-testid="world-seed">{displayed.seed}</code></div>
          </aside>
          <RegionMap world={displayed} selected={selected} select={select} />
          <ColonyPanel world={displayed} selected={selected} send={send} disabled={notLive} />
        </div>
        {tab === 'region' && <Timeline view={displayed} />}
        {tab === 'archive' && <Archive world={displayed} selected={selected} send={send} active={Boolean(viewing)} exit={() => setViewing(null)} disabled={busy}
          seek={quarter => switchWith(async () => { setViewing(await client.ask<WorldView>({ kind: 'replay', quarter })); announce(`已打开第 ${quarter} 季的历史回放。`) })} />}
        {tab === 'lab' && <Laboratory selected={selected} busy={busy} result={experiment}
          fork={() => switchWith(async () => {
            const copy = await client.ask<SnapshotReply>({ kind: 'fork', label: '分叉' })
            await saveSlot({ ...copy, id: crypto.randomUUID() }, 0); await refreshSlots(); announce('分叉已保存。')
          })}
          run={years => switchWith(async () => { setExperiment(await client.ask<LabResult>({ kind: 'lab', years, settlement: selected })); announce('配对实验已完成。') })}
          exportResult={result => download(`htm-experiment-${result.id.slice(0, 12)}.json`, JSON.stringify(result, null, 2))} />}
        {tab === 'saves' && <section className="below panel saves">
          <div className="section-title"><h2>世界存档</h2>{renderCall('导出当前世界', async () => {
            const snapshot = await client.ask<SnapshotReply>({ kind: 'snapshot' }); download(`htm-${snapshot.seed}-q${snapshot.quarter}.json`, snapshot.raw)
          })}</div>
          <label className="import-control">导入 SAVE V1<input data-testid="import-save" type="file" accept=".json,application/json" disabled={busy} onChange={event => {
            const f = event.currentTarget.files?.[0]; event.currentTarget.value = ''
            if (f) switchWith(async () => {
              if (f.size > maxSaveBytes) throw new Error('存档超过 64 MiB 上限。')
              await switchWorld({ kind: 'load', raw: await f.text() }); announce('已验证并导入世界。')
            })
          }} /></label>
          {renderCall('另存当前进度', async () => {
            const copy = await client.ask<SnapshotReply>({ kind: 'fork', label: '存档副本' })
            const slot = await saveSlot({ ...copy, id: crypto.randomUUID() }, 0)
            const next = await client.ask<WorldView>({ kind: 'load', raw: copy.raw })
            active.current = { id: slot.id, revision: slot.revision, savedAtQuarter: slot.quarter, dirty: false }
            remember(slot.id); setWorld(next); await refreshSlots(); announce('已另存当前进度。')
          })}
          <ul className="slot-list">{slots.map(slot => <li key={slot.id}>
            {renderCall(`${slot.name} · 第 ${slot.quarter} 季`, async () => {
              const next = await switchWorld({ kind: 'slot', id: slot.id }); announce(`已恢复 ${next.experiment.label}。`)
            })}<code>{slot.seed}</code></li>)}</ul>
        </section>}
        <footer><span>DEC-0009 · MODEL {identity.modelVersion} · RNG {identity.rng} · SAVE {identity.save}</span><a href="/third-party-notices.txt">第三方软件许可</a></footer>
      </>}
    </main>
    {newDialog && <SeedDialog initial={defaultSeed} close={() => setNewDialog(false)} busy={busy} submit={value => switchWith(async () => {
      await switchWorld({ kind: 'new', seed: value }); setNewDialog(false); announce('新世界已开辟。')
    })} />}
    {busy && <span className="work-status" aria-live="polite">正在处理…</span>}
  </>
}

const mount = document.getElementById('root')!
createRoot(mount).render(<App />)
