// Diagram coordinates for a fictional study region. Stable IDs are from DEC-0009.
export const sites = [
  { id: 101, code: 'S1', name: '河湾', terrain: '曲流河岸', x: 465, y: 344, color: '#bf7842' },
  { id: 102, code: 'S2', name: '黄土台地', terrain: '旱作台地', x: 342, y: 202, color: '#c79a45' },
  { id: 103, code: 'S3', name: '沼泽边缘', terrain: '低地湿原', x: 698, y: 440, color: '#67947d' },
  { id: 104, code: 'S4', name: '山麓', terrain: '山前林谷', x: 246, y: 411, color: '#83815c' },
  { id: 105, code: 'S5', name: '冲积扇', terrain: '河流冲积平原', x: 624, y: 266, color: '#c49347' },
  { id: 106, code: 'S6', name: '高地草原', terrain: '开阔高地', x: 812, y: 163, color: '#8c9f60' },
] as const
export const siteName = (id: number) => sites.find(s => s.id === id)?.name ?? '未知聚落'
export const archetypeNames: Record<string, string> = {
  BUREAUCRATIC_PROTO_STATE: '行政型早期政体', REDISTRIBUTIVE_CHIEFDOM: '再分配型酋邦',
  COUNCIL_CONFEDERATION: '议事联盟', EGALITARIAN_COMMONS: '自治共同体', HYBRID_POLITY: '混合组织',
}
