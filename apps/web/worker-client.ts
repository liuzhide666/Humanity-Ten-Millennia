import type { WorkerReply, WorkerRequest, WorkerResponse } from './messages'

export function createClient() {
  const worker = new Worker(new URL('./world.worker.ts', import.meta.url), { type: 'module' })
  let next = 0
  let broken = false
  const requests = new Map<number, { resolve: (value: WorkerResponse) => void; reject: (reason: Error) => void }>()
  worker.onmessage = ({ data }: MessageEvent<WorkerReply>) => {
    const pending = requests.get(data.id)
    if (!pending) return
    requests.delete(data.id)
    if (data.error) pending.reject(new Error(data.error))
    else if (data.value) pending.resolve(data.value)
    else pending.reject(new Error('模拟返回空结果。'))
  }
  const fail = () => {
    broken = true
    for (const request of requests.values()) request.reject(new Error('模拟线程停止。已保存的世界可在重新打开后恢复。'))
    requests.clear()
  }
  worker.onerror = fail
  worker.onmessageerror = fail
  return {
    ask<T extends WorkerResponse>(request: WorkerRequest): Promise<T> {
      if (broken) return Promise.reject(new Error('模拟线程不可用。'))
      const id = ++next
      return new Promise((resolve, reject) => {
        requests.set(id, { resolve: value => resolve(value as T), reject })
        worker.postMessage({ id, request })
      })
    },
    close() { worker.terminate(); fail() },
  }
}
