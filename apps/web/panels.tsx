import { useEffect, useRef, useState } from 'react'
import { archetype, institutionKeys, laborKeys, population, seasonNames, type Labor, type Settlement } from '../../packages/engine/model'
import { archetypeNames, siteName, sites } from '../../packages/world-data/region'
import type { Command, Tick } from '../../packages/engine/simulation'
import type { LabResult, WorldView } from './messages'

const nf = new Intl.NumberFormat('en-US', { maximumFractionDigits: 0 })
export const integer = (n: number) => nf.format(n)
export const tonnes = (g: number) => `${(g / 1_000_000).toLocaleString('en-US', { maximumFractionDigits: 2 })} 吨`
export const decimal = (n: number) => n.toLocaleString('en-US', { maximumFractionDigits: 1 })
const laborNames = { agr: '农业', forage: '采集', craft: '工艺', build: '建设', public: '公共事务', knowledge: '知识传承' }
const institutionNames = { C: '权力集中', P: '政治参与', A: '行政专业化', R: '公共再分配', U: '地方自治' }
export function quarterName(q: number) { return `公元前 ${7000 - Math.floor(q / 4)} 年 · ${seasonNames[q % 4]}` }

function Pair({ name, children }: { name: string; children: React.ReactNode }) { return <div><dt>{name}</dt><dd>{children}</dd></div> }

function AgeChart({ settlement }: { settlement: Settlement }) {
  const ages = Array.from({ length: 10 }, (_, i) => population(settlement.age_quarters, i * 40, (i + 1) * 40))
  const peak = Math.max(...ages, 1)
  return <figure className="age-chart" data-testid="age-chart" aria-label={`年龄分布。${ages.map((n, i) => `${i * 10}到${i * 10 + 9}岁有${n}人`).join('，')}，末组含百岁以上存活者。`}>
    <figcaption>年龄结构 <span>每组十岁</span></figcaption>
    <div className="age-bars">{ages.map((n, i) => <div key={i} title={`${i * 10}–${i * 10 + 9} 岁 · ${n} 人`}>
      <div style={{ height: `${n > 0 ? Math.max(5, n / peak * 100) : 0}%` }} /><small>{i * 10}</small>
    </div>)}</div>
  </figure>
}

export function ColonyPanel({ world, selected, send, disabled }: { world: WorldView; selected: number; send: (c: Command) => void; disabled: boolean }) {
  const [tab, setTab] = useState('view')
  const site = sites.find(s => s.id === selected)!
  const s = world.region.find(s => s.settlement_id === selected)!
  const last = world.last?.settlements.find(s => s.id === selected)
  const policy = world.policy[selected]
  const pending = world.pending.filter(order => order.command.settlement === selected && order.due === world.quarter)
  const reserve = policy?.reserve ?? world.reserve
  return <aside className="colony panel" aria-label="聚落详情">
    <header className="colony-title"><div><span className="eyebrow">{site.code} · {site.terrain}</span><h2>{site.name}</h2></div><span className="colony-pop"><strong>{integer(population(s.age_quarters))}</strong><small>人口</small></span></header>
    <div className="colony-tabs" aria-label="聚落信息类别">
      {[['view', '聚落总览'], ['labor', '劳动与建设'], ['society', '公共议事']].map(([id, label]) => <button key={id} className={tab === id ? 'tab-active' : ''} aria-pressed={tab === id} onClick={() => setTab(id)}>{label}</button>)}
    </div>
    <div className="colony-body">
      {pending.length > 0 && <p className="pending-note">待执行 {pending.length} 项 <small>下一季度结算</small></p>}
      {tab === 'view' && <>
        <dl className="metric-list">
          <Pair name="谷物库存">{tonnes(s.grain_stock_g)}</Pair><Pair name="粮仓容量">{tonnes(s.granary_cap_g)}</Pair>
          <Pair name="可用木材">{decimal(s.timber_m3)} m³</Pair><Pair name="可用石材">{decimal(s.stone_kg)} kg</Pair>
          <Pair name="工具存量">{decimal(s.tools_units)} 件当量</Pair><Pair name="耕地 / 可耕地">{decimal(s.cultivated_ha)} / {decimal(s.arable_ha)} ha</Pair>
          <Pair name="土壤肥力">{s.soil_fertility.toFixed(2)}</Pair><Pair name="林木存量">{integer(s.forest_m3)} m³</Pair>
          <Pair name="剩余石矿">{integer(s.stone_deposit_kg)} kg</Pair><Pair name="气候水分系数">{s.climate_w.toFixed(2)}</Pair>
          <Pair name="上季摄入">{last ? `${integer(last.kcal)} kcal/人·日` : '尚未结算'}</Pair>
        </dl>
        <AgeChart settlement={s} />
        {last && <p className="support-text">出生 {last.births} · 死亡 {last.deaths} · 迁入 {last.arriving} · 迁出 {last.leaving}</p>}
      </>}
      {tab === 'labor' && <LaborPanel key={selected} selected={selected} current={policy?.labor ?? s.labor_alloc} last={last}
        send={send} disabled={disabled} pending={pending.map(order => order.command.type)} priority={policy?.priority ?? 'adaptive'} />}
      {tab === 'society' && <>
        <div className="society-label">{archetypeNames[archetype(s.inst)]}</div>
        <dl className="institution-list">{institutionKeys.map(k => <div key={k}><dt>{institutionNames[k]}</dt><dd><span className="meter"><i style={{ width: `${s.inst[k] * 100}%` }} /></span><strong>{s.inst[k].toFixed(2)}</strong></dd></div>)}</dl>
        <div className="rule"><h3>公共储备 <small>{reserve ? '已开启' : '已关闭'}</small></h3>
          <p>影响粮食调剂缓冲、仓内损耗和公共粮仓扩建。</p>
          <button className="action" disabled={disabled || pending.some(o => o.command.type === 'reserve')} onClick={() => send({ type: 'reserve', settlement: selected, enabled: !reserve })}>
            {reserve ? '关闭公共储备' : '开启公共储备'}
          </button>
        </div>
        <p className="support-text">制度区间、极化和急性饥饿风险均属研究模型。居民薪柴需求暂按人口计入林木扣减。</p>
      </>}
    </div>
  </aside>
}

function LaborPanel({ selected, current, last, priority, pending, send, disabled }: {
  selected: number; current: Labor; last: Tick['settlements'][number] | undefined; priority: string;
  pending: Command['type'][]; send: (command: Command) => void; disabled: boolean;
}) {
  const [draft, setDraft] = useState<Record<keyof Labor, string>>(() => Object.fromEntries(laborKeys.map(k => [k, String(Math.round(current[k] * 100))])) as Record<keyof Labor, string>)
  const [target, setTarget] = useState('2')
  const allocation = Object.fromEntries(laborKeys.map(k => [k, draft[k].trim() ? Number(draft[k]) / 100 : NaN])) as Labor
  const total = laborKeys.reduce((sum, key) => sum + allocation[key], 0)
  const draftValid = laborKeys.every(k => Number.isFinite(allocation[k]) && allocation[k] >= 0 && allocation[k] <= 1)
  return <>
    <div className="label-row"><h3>劳动意向</h3><button className="text-button" onClick={() => setDraft({ agr: '30', forage: '15', craft: '5', build: '40', public: '5', knowledge: '5' })}>优先建设</button></div>
    <div className="labor-inputs">{laborKeys.map(k => <label key={k}>{laborNames[k]} <span><input type="number" aria-label={`${laborNames[k]}比例`} min="0" max="100" step="1" value={draft[k]} onChange={e => setDraft({ ...draft, [k]: e.target.value })} />%</span></label>)}</div>
    <p className="support-text">合计 {Number.isFinite(total) ? decimal(total * 100) : '—'}%。行政最低劳动由制度决定。</p>
    <div className="button-row">
      <button className="action" disabled={disabled || pending.includes('labor') || !draftValid || Math.abs(total - 1) > 1e-9} onClick={() => send({ type: 'labor', settlement: selected, shares: allocation })}>提交劳动配置</button>
      <button className="ghost" disabled={disabled || pending.includes('labor')} onClick={() => send({ type: 'labor', settlement: selected, shares: null })}>交由聚落</button>
    </div>
    {last && <p className="support-text">上季实际用工 {laborKeys.map(k => `${laborNames[k]} ${decimal(last.labor[k])}`).join(' · ')}</p>}
    <div className="rule"><h3>粮仓扩建</h3><label className="inline-label">申请容量 <input type="number" aria-label="申请容量（吨）" min="0.5" max="4" step="0.5" value={target} onChange={e => setTarget(e.target.value)} /> 吨</label>
      <p>按木材、石料和建设劳动结算。余下的建设劳动用于伐木和采石。</p>
      <button className="action" disabled={disabled || pending.includes('granary') || Number(target) < 0.5 || Number(target) > 4} onClick={() => send({ type: 'granary', settlement: selected, tonnes: Number(target) })}>申请扩建粮仓</button>
      {last && <p className="support-text" data-testid="build-receipt">上季实际新增 {tonnes(last.capacityAdded)}。{last.capacityAdded > 0 ? '已扣减建材与劳动。' : '需要核对建材和可用劳动。'}</p>}
    </div>
    <label className="inline-label">原料生产 <select disabled={disabled || pending.includes('production')} value={priority} onChange={e => send({ type: 'production', settlement: selected, priority: e.target.value as 'adaptive' | 'timber' | 'stone' })}>
      <option value="adaptive">聚落自行安排</option><option value="timber">优先伐木</option><option value="stone">优先采石</option>
    </select></label>
    {last && <p className="support-text">上季产出木材 {decimal(last.timberHarvest)} m³、石材 {decimal(last.stoneHarvest)} kg、工具 {decimal(last.toolsMade)} 件当量。</p>}
  </>
}

export function Curves({ series, label }: { series: { value: number[]; color: string }[]; label: string }) {
  const canvas = useRef<HTMLCanvasElement>(null)
  useEffect(() => {
    const node = canvas.current!
    const draw = () => {
      const w = node.clientWidth, h = node.clientHeight, ratio = Math.min(2, devicePixelRatio || 1)
      if (!w || !h) return
      node.width = Math.round(w * ratio); node.height = Math.round(h * ratio)
      const ctx = node.getContext('2d')!; ctx.scale(ratio, ratio)
      const values = series.flatMap(line => line.value)
      const max = Math.max(1, ...values), min = Math.min(...values, max * .82)
      const left = 52, right = w - 16, top = 9, bottom = h - 21
      ctx.font = '11px system-ui'; ctx.fillStyle = '#b2b09e'; ctx.strokeStyle = '#ffffff19'
      for (let i = 0; i < 4; i++) {
        const y = top + (bottom - top) * i / 3
        ctx.beginPath(); ctx.moveTo(left, y); ctx.lineTo(right, y); ctx.stroke()
        ctx.fillText(decimal(max - (max - min) * i / 3), 2, y + 4)
      }
      for (const line of series) {
        ctx.beginPath(); ctx.strokeStyle = line.color; ctx.lineWidth = 2
        line.value.forEach((value, i) => {
          const x = left + (right - left) * i / Math.max(1, line.value.length - 1)
          const y = top + (bottom - top) * (max - value) / Math.max(1e-12, max - min)
          if (i === 0) ctx.moveTo(x, y); else ctx.lineTo(x, y)
        }); ctx.stroke()
      }
    }
    const observer = new ResizeObserver(draw); observer.observe(node); draw()
    return () => observer.disconnect()
  }, [series])
  return <canvas className="curves" ref={canvas} aria-label={label} role="img" />
}

export function Timeline({ view }: { view: WorldView }) {
  const [metric, setMetric] = useState<'total_pop' | 'total_grain_kg' | 'pop_weighted_kcal_day'>('total_pop')
  const ticks = view.trend
  return <section className="below panel timeline">
    <div className="section-title"><h2>流域纪事</h2><select aria-label="流域走势指标" value={metric} onChange={e => setMetric(e.target.value as typeof metric)}>
      <option value="total_pop">人口（人）</option><option value="total_grain_kg">存粮（kg）</option><option value="pop_weighted_kcal_day">摄入（kcal/人·日）</option>
    </select></div>
    {ticks.length >= 2 ? <Curves label={`流域走势，已记录 ${view.quarter} 个季度`} series={[{ color: '#dfb66e', value: ticks.map(t => t[metric]) }]} /> : <p className="empty-line">推进两个季度后可查看趋势。</p>}
  </section>
}

export function Archive({ world, selected, send, seek, active, exit, disabled }: { world: WorldView; selected: number; send: (c: Command) => void; seek: (q: number) => void; active: boolean; exit: () => void; disabled: boolean }) {
  const [q, setQuarter] = useState('0')
  return <section className="below panel archive">
    <div className="section-title"><h2>历史留档</h2>{active && <button className="action" onClick={exit}>返回当前世界</button>}</div>
    <div className="archive-tools">
      <form onSubmit={e => { e.preventDefault(); seek(Number(q)) }}><label className="inline-label">回放至第 <input type="number" min="0" max={world.quarter} step="1" value={q} onChange={e => setQuarter(e.target.value)} /> 季</label><button className="ghost" disabled={disabled}>查看回放</button></form>
      <button className="ghost" disabled={disabled || active || world.pending.some(o => o.due === world.quarter && o.command.type === 'climate' && o.command.settlement === selected)} onClick={() => send({ type: 'climate', settlement: selected, water: 0.2 })}>施加一季干旱</button>
    </div>
    <p className="support-text">档案显示截至当前查看点的最近十二季。干旱指令属于气候干预实验。</p>
    <ol className="history-events" data-testid="history-events">
      {[...world.recent].reverse().map(tick => <li key={tick.summary.quarter}>
        <time>{quarterName(tick.summary.quarter)}</time>
        <p>{tick.summary.total_pop.toLocaleString('en-US')} 人 · 出生 {tick.summary.births} · 死亡 {tick.summary.deaths} · 流域存粮 {tonnes(tick.summary.total_grain_kg * 1000)}</p>
        {tick.settlements.filter(r => r.climate <= .45 || r.harvest > 0 || r.capacityAdded > 0).map(r => <p key={r.id}>
          {siteName(r.id)} {r.climate <= .45 && <strong className="crisis">干旱（水分 {r.climate.toFixed(2)}）</strong>}
          {r.harvest > 0 && <span> 收获 {tonnes(r.harvest)}</span>}{r.capacityAdded > 0 && <span> 新增粮仓 {tonnes(r.capacityAdded)}</span>}
        </p>)}
        {tick.migrations.map(r => <p key={`${r.from}-${r.to}`}>{siteName(r.from)} → {siteName(r.to)} · 1 人迁移</p>)}
        {tick.trade.map(r => <p key={`${r.from}-${r.to}`}>{siteName(r.from)} → {siteName(r.to)} · 粮食调剂 {tonnes(r.grams)}</p>)}
      </li>)}
    </ol>
  </section>
}

export function Laboratory({ selected, busy, run, fork, result, exportResult }: { selected: number; busy: boolean; run: (years: number) => void; fork: () => void; result: LabResult | null; exportResult: (result: LabResult) => void }) {
  const [years, setYears] = useState('25')
  const [metric, setMetric] = useState<'pop' | 'grain' | 'kcal' | 'deaths' | 'migration' | 'C' | 'P' | 'A' | 'R' | 'U'>('pop')
  return <section className="below panel lab">
    <div className="section-title"><h2>社会实验室</h2><button className="ghost" onClick={fork} disabled={busy}>创建历史分叉</button></div>
    <p className="support-text">从当前世界复制共同起点。有储备和无储备的政策分支使用相同种子。</p>
    <form className="lab-form" onSubmit={e => { e.preventDefault(); run(Number(years)) }}>
      <label className="inline-label">{siteName(selected)} · 推进 <input type="number" min="1" max="500" step="1" value={years} onChange={e => setYears(e.target.value)} /> 年</label>
      <button className="action" disabled={busy}>运行配对实验</button>
    </form>
    {result && <div data-testid="lab-result" className="lab-result">
      <div className="label-row"><h3>{siteName(result.settlement)} · 同种子配对 · {result.years} 年</h3><button className="text-button" onClick={() => exportResult(result)}>导出结果</button></div>
      <div className="legend"><span className="branch-a">A 开启公共储备</span><span className="branch-b">B 关闭公共储备</span></div>
      <label className="inline-label">比较指标 <select value={metric} onChange={e => setMetric(e.target.value as typeof metric)}>
        <option value="pop">人口</option><option value="grain">存粮（克）</option><option value="kcal">营养</option><option value="deaths">累计死亡</option><option value="migration">净迁移</option>
        {institutionKeys.map(k => <option key={k} value={k}>{institutionNames[k]}</option>)}
      </select></label>
      <Curves label={`双分支比较，指标 ${metric}`} series={[{ color: '#dcab65', value: result.a.map(p => p[metric]) }, { color: '#86c5af', value: result.b.map(p => p[metric]) }]} />
      <p className="support-text">起点第 {result.from} 季 · 干预在第 {result.interventions[0].due} 季开始时生效 · 种子 {result.seed}。结论限于本次配对。</p>
      <div className="lab-numbers"><span>A 终值 <strong>{decimal(result.a.at(-1)![metric])}</strong></span><span>B 终值 <strong>{decimal(result.b.at(-1)![metric])}</strong></span></div>
    </div>}
  </section>
}
