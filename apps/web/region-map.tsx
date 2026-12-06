import { useEffect, useRef, useState, type PointerEvent } from 'react'
import { sites } from '../../packages/world-data/region'
import { population, seasonNames } from '../../packages/engine/model'
import type { WorldView } from './messages'

const width = 1040, height = 640
const waterway = [[483, -25], [475, 63], [524, 124], [519, 186], [443, 249], [432, 317], [501, 386], [578, 396], [608, 475], [690, 533], [680, 677]]
const stream = [[1080, 256], [936, 276], [844, 298], [742, 268], [667, 312], [589, 365], [501, 386]]
const wetland = [[615, 404], [665, 372], [765, 370], [810, 431], [777, 503], [700, 543], [647, 502]]
const seasons = [
  { paper: '#d9cf9d', wash: '#868f56', grove: '#596844', river: '#608e89', farm: '#ad9052' },
  { paper: '#d6c48d', wash: '#748149', grove: '#4b6340', river: '#548784', farm: '#a78b42' },
  { paper: '#ddc08a', wash: '#94905a', grove: '#746647', river: '#668b87', farm: '#b77a38' },
  { paper: '#d5d5c0', wash: '#a4a791', grove: '#6e8071', river: '#819995', farm: '#9c9675' },
]

function random(seed: number) {
  return () => {
    seed = (Math.imul(seed, 1664525) + 1013904223) >>> 0
    return seed / 4294967296
  }
}
function line(ctx: CanvasRenderingContext2D, nodes: number[][]) {
  ctx.beginPath(); ctx.moveTo(...nodes[0] as [number, number])
  for (let i = 1; i < nodes.length - 1; i++) {
    const [x, y] = nodes[i], [nx, ny] = nodes[i + 1]
    ctx.quadraticCurveTo(x, y, (x + nx) / 2, (y + ny) / 2)
  }
  ctx.lineTo(...nodes.at(-1)! as [number, number])
}
function oval(ctx: CanvasRenderingContext2D, x: number, y: number, w: number, h: number, fill: string) {
  ctx.beginPath(); ctx.ellipse(x, y, w, h, 0, 0, Math.PI * 2); ctx.fillStyle = fill; ctx.fill()
}
function pine(ctx: CanvasRenderingContext2D, x: number, y: number, scale: number, color: string) {
  ctx.beginPath(); ctx.moveTo(x - scale * .52, y + scale * .28); ctx.lineTo(x, y - scale); ctx.lineTo(x + scale * .45, y + scale * .28); ctx.closePath()
  ctx.fillStyle = color; ctx.fill()
  ctx.strokeStyle = 'rgba(39,42,23,.24)'; ctx.lineWidth = .65; ctx.stroke()
}
function hill(ctx: CanvasRenderingContext2D, x: number, y: number, size: number, shade: number, rand: () => number) {
  const peakY = y - size * .8
  ctx.fillStyle = `rgba(111,95,61,${shade})`
  ctx.beginPath(); ctx.moveTo(x - size * .84, y + size * .28); ctx.lineTo(x - size * .35, y - size * .2)
  ctx.lineTo(x, peakY); ctx.lineTo(x + size * .34, y - size * .27); ctx.lineTo(x + size * .85, y + size * .32)
  ctx.quadraticCurveTo(x, y + size * .11, x - size * .84, y + size * .28); ctx.fill()
  ctx.strokeStyle = 'rgba(82,68,42,.26)'; ctx.lineWidth = 1.3; ctx.stroke()
  ctx.fillStyle = 'rgba(246,230,181,.29)'
  ctx.beginPath(); ctx.moveTo(x - size * .8, y + size * .24); ctx.lineTo(x, peakY); ctx.lineTo(x - size * .07, y - size * .22); ctx.lineTo(x - size * .2, y + size * .18); ctx.fill()
  for (let i = 0; i < 12; i++) {
    const t = .16 + rand() * .8, ax = x + t * size * .65, ay = peakY + t * size
    ctx.beginPath(); ctx.moveTo(ax, ay); ctx.quadraticCurveTo(ax - size * .12, ay + size * .09, ax - size * .12 - rand() * 6, ay + size * .16)
    ctx.strokeStyle = 'rgba(88,70,45,.20)'; ctx.lineWidth = .85; ctx.stroke()
  }
}

function makeTerrain(season: number) {
  const canvas = document.createElement('canvas'); canvas.width = width; canvas.height = height
  const ctx = canvas.getContext('2d')!
  const paint = seasons[season]
  const next = random(513209)
  ctx.fillStyle = paint.paper; ctx.fillRect(0, 0, width, height)
  for (let i = 0; i < 390; i++) {
    const x = next() * width, y = next() * height, r = 24 + next() * 185
    const ink = ctx.createRadialGradient(x, y, 0, x, y, r)
    ink.addColorStop(0, (i % 4 ? paint.wash : '#9b7145') + '22'); ink.addColorStop(1, paint.paper + '00')
    ctx.fillStyle = ink; ctx.fillRect(x - r, y - r, 2 * r, 2 * r)
  }
  for (let i = 0; i < 39; i++) {
    const nodes = Array.from({ length: 25 }, (_, j) => [j * 47 - 43, i * 18 - 55 + 18 * Math.sin(j * .42 + i * .4) + 10 * Math.cos(j * .9 - i * .67)])
    line(ctx, nodes); ctx.strokeStyle = i % 5 === 0 ? 'rgba(85,72,47,.19)' : 'rgba(85,72,47,.09)'; ctx.lineWidth = .75; ctx.stroke()
  }
  ctx.fillStyle = '#7d9f8977'; line(ctx, [...wetland, wetland[0]]); ctx.fill()
  for (let i = 0; i < 130; i++) {
    const x = 655 + next() * 138, y = 400 + next() * 106
    ctx.strokeStyle = 'rgba(47,90,73,.22)'; ctx.lineWidth = .65
    ctx.beginPath(); ctx.moveTo(x, y); ctx.quadraticCurveTo(x + 6, y - 2, x + 10 + next() * 7, y); ctx.stroke()
  }
  const ridges = [[18, 75, 110], [74, 107, 83], [134, 51, 96], [208, 113, 77], [40, 305, 110], [126, 344, 86], [34, 425, 83], [966, 92, 91], [1013, 135, 83], [945, 181, 55], [930, 594, 85]]
  for (const [x, y, s] of ridges) hill(ctx, x, y, s, season === 3 ? .24 : .36, next)
  const groves = [[132, 245, 82, 61], [156, 412, 66, 65], [221, 330, 56, 41], [332, 531, 110, 75], [484, 495, 70, 47], [860, 385, 98, 65], [962, 292, 84, 70], [745, 110, 70, 32], [550, 98, 45, 55], [866, 551, 73, 65]]
  for (const [x, y, rx, ry] of groves) {
    const trees = Array.from({ length: 85 }, () => {
      const angle = next() * 2 * Math.PI, radius = Math.sqrt(next())
      return [x + rx * radius * Math.cos(angle), y + ry * radius * Math.sin(angle), 3 + next() * 7]
    }).sort((a, b) => a[1] - b[1])
    ctx.globalAlpha = .57
    for (const [tx, ty, ts] of trees) pine(ctx, tx, ty, ts, paint.grove)
    ctx.globalAlpha = 1
  }
  for (const [nodes, riverWidth] of [[stream, 20], [waterway, 31]] as const) {
    ctx.lineCap = 'round'; ctx.lineJoin = 'round'
    line(ctx, nodes); ctx.strokeStyle = '#ead9ad'; ctx.lineWidth = riverWidth + 8; ctx.stroke()
    ctx.strokeStyle = '#486f68'; ctx.lineWidth = riverWidth + 1; ctx.stroke()
    ctx.strokeStyle = paint.river; ctx.lineWidth = riverWidth - 3; ctx.stroke()
    ctx.strokeStyle = '#c0c7a279'; ctx.lineWidth = 1; ctx.stroke()
  }
  for (let i = 0; i < 29_000; i++) {
    ctx.fillStyle = i % 3 ? 'rgba(66,52,28,.095)' : 'rgba(250,233,192,.22)'
    ctx.fillRect(next() * width, next() * height, .45 + next() * 1.4, .45 + next() * .9)
  }
  const fade = ctx.createRadialGradient(width / 2, height / 2, 150, width / 2, height / 2, 655)
  fade.addColorStop(0, '#66533500'); fade.addColorStop(1, '#6653358c'); ctx.fillStyle = fade; ctx.fillRect(0, 0, width, height)
  ctx.strokeStyle = '#82734e'; ctx.lineWidth = 1; ctx.strokeRect(13.5, 13.5, width - 27, height - 27)
  return canvas
}

function drawHut(ctx: CanvasRenderingContext2D, x: number, y: number, size: number, roof: string) {
  oval(ctx, x + size * .25, y + size * .15, size * 1.1, size * .28, 'rgba(60,48,30,.22)')
  ctx.fillStyle = '#e7cf95'; ctx.fillRect(x - size * .57, y - size * .48, size * 1.14, size * .55)
  ctx.fillStyle = '#58462f'; ctx.fillRect(x - size * .13, y - size * .28, size * .22, size * .35)
  ctx.beginPath(); ctx.moveTo(x - size * .78, y - size * .43); ctx.lineTo(x - size * .05, y - size * 1.05)
  ctx.lineTo(x + size * .71, y - size * .43); ctx.closePath(); ctx.fillStyle = roof; ctx.fill()
  ctx.strokeStyle = '#574332'; ctx.lineWidth = .85; ctx.stroke()
}

function drawRoutes(ctx: CanvasRenderingContext2D, world: WorldView, time: number) {
  for (const link of [...(world.last?.trade ?? []), ...(world.last?.migrations ?? [])]) {
    const a = sites.find(site => site.id === link.from)!, b = sites.find(site => site.id === link.to)!
    const isTrade = 'grams' in link
    const mx = (a.x + b.x) / 2, my = (a.y + b.y) / 2 - 34
    ctx.strokeStyle = isTrade ? '#875b36ce' : '#416960'; ctx.lineWidth = 1.8; ctx.setLineDash([5, 5])
    ctx.beginPath(); ctx.moveTo(a.x, a.y); ctx.quadraticCurveTo(mx, my, b.x, b.y); ctx.stroke(); ctx.setLineDash([])
    const t = time ? (time * .0012 + (a.id % 7) / 8) % 1 : .55, k = 1 - t
    oval(ctx, k * k * a.x + 2 * k * t * mx + t * t * b.x, k * k * a.y + 2 * k * t * my + t * t * b.y, 4, 4, isTrade ? '#fff2bc' : '#537973')
  }
}
function drawSites(ctx: CanvasRenderingContext2D, world: WorldView, selected: number, season: number) {
  for (const site of sites) {
    const { x, y, id } = site, s = world.region.find(item => item.settlement_id === id)!
    const count = population(s.age_quarters)
    if (s.cultivated_ha) {
      ctx.save(); ctx.translate(x + 25, y - 12); ctx.rotate(-.26)
      const area = 18 + s.cultivated_ha * .27
      ctx.fillStyle = seasons[season].farm; ctx.globalAlpha = .65; ctx.fillRect(-5, -8, area, 20)
      ctx.globalAlpha = .58; ctx.strokeStyle = '#fff0b9'; ctx.lineWidth = 1
      for (let column = 0; column < area; column += 5) { ctx.beginPath(); ctx.moveTo(column, -7); ctx.lineTo(column - 4, 11); ctx.stroke() }
      ctx.restore()
    }
    if (count > 0) {
      const huts = Math.min(11, 2 + Math.floor(count / 65))
      for (let i = 0; i < huts; i++) drawHut(ctx, x - 19 + i % 4 * 12, y + Math.floor(i / 4) * 8, 7 + (i % 3), '#81563e')
      drawHut(ctx, x + 11, y - 10, 11 + Math.min(6, s.granary_cap_g / 25_000_000), '#535e48')
    }
    const active = id === selected
    const label = `${site.code}  ${site.name}`
    ctx.font = `${active ? '700' : '600'} 14px system-ui, sans-serif`
    const textWidth = ctx.measureText(label).width + 19
    ctx.fillStyle = active ? '#26382c' : '#f1dfb6'
    ctx.strokeStyle = active ? '#e3c276' : '#7b6e4c'; ctx.lineWidth = active ? 1.6 : .85
    ctx.beginPath(); ctx.roundRect(x - textWidth / 2, y + 15, textWidth, 25, 4); ctx.fill(); ctx.stroke()
    ctx.textAlign = 'center'; ctx.textBaseline = 'middle'; ctx.fillStyle = active ? '#fff0c1' : '#302d20'
    ctx.fillText(label, x, y + 27)
  }
}

function drawEvents(ctx: CanvasRenderingContext2D, world: WorldView, time: number) {
  for (const row of world.last?.settlements ?? []) {
    if (!row.capacityAdded && row.climate > .45 && !row.harvest) continue
    const site = sites.find(site => site.id === row.id)!
    const radius = 14 + (time ? (time * .028) % 12 : 9)
    ctx.strokeStyle = row.climate <= .45 ? '#984b31b8' : '#eace86c8'; ctx.lineWidth = 2
    ctx.beginPath(); ctx.arc(site.x, site.y - 7, radius, 0, Math.PI * 2); ctx.stroke()
  }
}

export function RegionMap({ world, selected, select }: { world: WorldView; selected: number; select: (id: number) => void }) {
  const canvas = useRef<HTMLCanvasElement>(null)
  const model = useRef({ world, selected })
  model.current = { world, selected }
  const [zoom, setZoom] = useState(1)
  const transform = useRef({ x: 0, y: 0, zoom: 1, scale: 1, left: 0, top: 0 })
  const drag = useRef<{ x: number; y: number; baseX: number; baseY: number; moved: boolean } | null>(null)
  function moveZoom(amount: number) {
    const value = Math.max(0.75, Math.min(2.5, transform.current.zoom + amount))
    transform.current.zoom = value; setZoom(value)
  }
  useEffect(() => {
    const target = canvas.current!, ctx = target.getContext('2d')!
    const inventory = new Map<number, HTMLCanvasElement>()
    const markers = document.createElement('canvas'); markers.width = width; markers.height = height
    const markerContext = markers.getContext('2d')!
    let markerWorld: WorldView | undefined, markerSelection = 0
    const reduced = window.matchMedia('(prefers-reduced-motion: reduce)')
    let frame = 0, lastShot = -100, size = { w: 0, h: 0, ratio: 1 }
    const observer = new ResizeObserver(([entry]) => {
      const { width: w, height: h } = entry.contentRect
      const ratio = Math.min(2, devicePixelRatio || 1)
      if (!w || !h) return
      size = { w, h, ratio }; target.width = Math.round(w * ratio); target.height = Math.round(h * ratio)
    })
    observer.observe(target)
    function paint(time: number) {
      frame = requestAnimationFrame(paint)
      if (size.w === 0 || (reduced.matches && time - lastShot < 100)) return
      lastShot = time
      const { world: current, selected: id } = model.current
      const { w, h, ratio } = size
      const t = reduced.matches ? 0 : time
      const matrix = transform.current
      const season = current.last?.summary.season ?? 0
      if (!inventory.has(season)) inventory.set(season, makeTerrain(season))
      if (current !== markerWorld || id !== markerSelection) {
        markerContext.clearRect(0, 0, width, height)
        drawSites(markerContext, current, id, season)
        markerWorld = current; markerSelection = id
      }
      ctx.setTransform(ratio, 0, 0, ratio, 0, 0)
      ctx.fillStyle = seasons[season].paper; ctx.fillRect(0, 0, w, h)
      matrix.scale = Math.min(w / width, h / height) * matrix.zoom
      matrix.left = (w - width * matrix.scale) / 2 + matrix.x
      matrix.top = (h - height * matrix.scale) / 2 + matrix.y
      ctx.translate(matrix.left, matrix.top); ctx.scale(matrix.scale, matrix.scale)
      ctx.drawImage(inventory.get(season)!, 0, 0)
      ctx.save(); ctx.beginPath(); ctx.rect(0, 0, width, height); ctx.clip()
      for (const [i, nodes] of [waterway, stream].entries()) {
        line(ctx, nodes); ctx.strokeStyle = '#e6e5b655'; ctx.lineWidth = 1.6
        ctx.setLineDash([8, 32, 2, 17]); ctx.lineDashOffset = -(t / 75 + i * 11) % 59; ctx.stroke(); ctx.setLineDash([])
      }
      if (t) for (let i = 0; i < 5; i++) {
        const x = (i * 225 + t / 510) % 1290 - 140
        oval(ctx, x, 63 + i * 102, 65, 9 + i % 2 * 4, '#f7ead818')
      }
      drawRoutes(ctx, current, t)
      ctx.drawImage(markers, 0, 0)
      drawEvents(ctx, current, t)
      ctx.font = '600 17px serif'; ctx.textAlign = 'left'; ctx.fillStyle = '#534e32aa'; ctx.fillText('北', width - 62, 44)
      ctx.beginPath(); ctx.moveTo(width - 45, 53); ctx.lineTo(width - 50, 68); ctx.lineTo(width - 55, 53); ctx.closePath(); ctx.fill()
      ctx.restore()
    }
    const wheel = (e: WheelEvent) => { if (e.ctrlKey || e.metaKey) { e.preventDefault(); moveZoom(e.deltaY < 0 ? .25 : -.25) } }
    target.addEventListener('wheel', wheel, { passive: false })
    frame = requestAnimationFrame(paint)
    return () => { cancelAnimationFrame(frame); observer.disconnect(); target.removeEventListener('wheel', wheel) }
  }, [])
  function start(e: PointerEvent<HTMLCanvasElement>) {
    if (!e.isPrimary || e.button !== 0) return
    const { x, y } = transform.current
    drag.current = { x: e.clientX, y: e.clientY, baseX: x, baseY: y, moved: false }
    e.currentTarget.setPointerCapture(e.pointerId)
  }
  function pan(e: PointerEvent<HTMLCanvasElement>) {
    const d = drag.current
    if (!d || !e.isPrimary) return
    const dx = e.clientX - d.x, dy = e.clientY - d.y
    if (Math.abs(dx) + Math.abs(dy) > 6) d.moved = true
    if (d.moved) { transform.current.x = d.baseX + dx; transform.current.y = d.baseY + dy }
  }
  function end(e: PointerEvent<HTMLCanvasElement>) {
    if (!drag.current || !e.isPrimary) return
    if (!drag.current.moved) {
      const bounds = e.currentTarget.getBoundingClientRect(), m = transform.current
      const x = (e.clientX - bounds.left - m.left) / m.scale, y = (e.clientY - bounds.top - m.top) / m.scale
      const hit = sites.find(site => Math.abs(x - site.x) < 62 && y >= site.y - 24 && y <= site.y + 41)
      if (hit) select(hit.id)
    }
    drag.current = null
  }
  return <section className="map-frame" aria-label="区域地图">
    <div className="map-caption"><span>两河流域 <span className="map-caption-sep">/</span> 虚构实验地形</span><strong>{world.last ? `上季 · ${seasonNames[world.last.summary.season]}` : seasonNames[0]}</strong></div>
    <div className="map-body">
      <canvas ref={canvas} onPointerDown={start} onPointerMove={pan} onPointerUp={end} onPointerCancel={() => { drag.current = null }} aria-label="六个聚落的地形与迁移地图" />
      <div className="zoom-pad">
        <button aria-label="放大地图" onClick={() => moveZoom(.25)}>+</button>
        <button aria-label="缩小地图" onClick={() => moveZoom(-.25)}>−</button>
        <button aria-label="复位地图" onClick={() => { Object.assign(transform.current, { x: 0, y: 0, zoom: 1 }); setZoom(1) }}>◎</button>
      </div>
    </div>
    <div className="map-key"><span><i className="water" />水系</span><span><i className="field" />耕地</span><span><i className="trade" />粮食调剂</span><span><i className="migration" />人口迁移</span><span className="map-scale" data-testid="map-zoom">{Math.round(zoom * 100)}%</span></div>
  </section>
}
