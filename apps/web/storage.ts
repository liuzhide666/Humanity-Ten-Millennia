export interface SlotInfo { id: string; name: string; seed: string; quarter: number; updated: number; revision: number }
interface SaveSlot extends SlotInfo { raw: string }
export type Draft = Pick<SaveSlot, 'id' | 'name' | 'seed' | 'quarter' | 'raw'>
let database: Promise<IDBDatabase> | undefined

function openDatabase() {
  return database ??= new Promise<IDBDatabase>((resolve, reject) => {
    const request = indexedDB.open('humanity-civilization-seed', 2)
    request.onupgradeneeded = event => {
      const db = request.result
      if (event.oldVersion === 0) db.createObjectStore('worlds', { keyPath: 'id' })
      const index = db.createObjectStore('world-index', { keyPath: 'id' })
      if (event.oldVersion === 1) {
        const cursor = request.transaction!.objectStore('worlds').openCursor()
        cursor.onsuccess = () => {
          const entry = cursor.result
          if (entry) {
            const { id, name, seed, quarter, updated, revision } = entry.value as SaveSlot
            index.put({ id, name, seed, quarter, updated, revision })
            entry.continue()
          }
        }
      }
    }
    request.onerror = () => { database = undefined; reject(request.error) }
    request.onblocked = () => { database = undefined; reject(new Error('存档数据库正在另一个页面升级。')) }
    request.onsuccess = () => {
      const db = request.result
      db.onversionchange = () => { db.close(); database = undefined }
      resolve(db)
    }
  })
}

function read<T>(request: IDBRequest<T>) {
  return new Promise<T>((resolve, reject) => {
    request.onsuccess = () => resolve(request.result)
    request.onerror = () => reject(request.error)
  })
}

export async function listSlots(): Promise<SlotInfo[]> {
  const db = await openDatabase()
  const slots: SlotInfo[] = await read(db.transaction('world-index').objectStore('world-index').getAll())
  return slots.sort((a, b) => b.updated - a.updated)
}

export async function readSlot(id: string): Promise<SaveSlot> {
  const db = await openDatabase()
  const slot: SaveSlot | undefined = await read(db.transaction('worlds').objectStore('worlds').get(id))
  if (!slot) throw new Error('找不到本地存档。')
  return slot
}

export async function saveSlot(draft: Draft, expectedRevision: number): Promise<SlotInfo> {
  const db = await openDatabase()
  return new Promise((resolve, reject) => {
    const tx = db.transaction(['worlds', 'world-index'], 'readwrite')
    const store = tx.objectStore('worlds')
    const index = tx.objectStore('world-index')
    const lookup = index.get(draft.id)
    const info: SlotInfo = { id: draft.id, name: draft.name, seed: draft.seed, quarter: draft.quarter, updated: Date.now(), revision: expectedRevision + 1 }
    let conflict = false
    lookup.onsuccess = () => {
      const previous = lookup.result as SlotInfo | undefined
      if ((previous?.revision ?? 0) !== expectedRevision) { conflict = true; tx.abort(); return }
      store.put({ ...draft, ...info })
      index.put(info)
    }
    tx.oncomplete = () => resolve(info)
    tx.onabort = () => reject(conflict ? new Error('另一窗口已保存该世界。当前进度仍在内存，请导出或另存分叉。') : new Error('保存失败，原有存档仍可读取。'))
    tx.onerror = () => reject(new Error('写入本地存档失败。'))
  })
}
