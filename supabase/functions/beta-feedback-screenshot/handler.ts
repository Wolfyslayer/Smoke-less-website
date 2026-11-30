const maxBytes = 5 * 1024 * 1024
const dispositions = {
  'image/png': 'png',
  'image/jpeg': 'jpg',
  'image/webp': 'webp',
} as const
const cors = {
  'Access-Control-Allow-Origin': 'https://wolfyslayer.online',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'GET, PUT, OPTIONS',
  'Access-Control-Expose-Headers': 'Content-Disposition',
  'Cache-Control': 'no-store',
  'X-Content-Type-Options': 'nosniff',
  Vary: 'Origin',
}

function extension(contentType: string | null) {
  return contentType && Object.hasOwn(dispositions, contentType)
    ? dispositions[contentType as keyof typeof dispositions] : null
}

function hasImageSignature(bytes: Uint8Array, ext: string) {
  const matches = (offset: number, values: number[]) => values.every((value, index) => bytes[offset + index] === value)
  if (ext === 'png') return matches(0, [137, 80, 78, 71, 13, 10, 26, 10])
  if (ext === 'jpg') return matches(0, [255, 216, 255])
  return matches(0, [82, 73, 70, 70]) && matches(8, [87, 69, 66, 80])
}

async function readImage(body: ReadableStream<Uint8Array> | null) {
  if (!body) return null
  const bytes = new Uint8Array(maxBytes)
  const reader = body.getReader()
  let size = 0
  try {
    while (true) {
      const { value, done } = await reader.read()
      if (done) return bytes.subarray(0, size)
      if (value.length > maxBytes - size) {
        await reader.cancel()
        return null
      }
      bytes.set(value, size)
      size += value.length
    }
  } finally {
    reader.releaseLock()
  }
}

export type Dependencies = {
  access: (token: string, report: string, upload: boolean) => Promise<401 | 403 | 200>
  object: (report: string, init: RequestInit) => Promise<Response>
}

export function makeHandler({ access, object }: Dependencies) {
  return async (request: Request) => {
    const json = (status: number, data: Record<string, unknown>) => Response.json(data, { status, headers: cors })
    if (request.method === 'OPTIONS') return new Response(null, { status: 204, headers: cors })
    const upload = request.method === 'PUT'
    if (!upload && request.method !== 'GET') return json(405, { error: 'Method not allowed' })
    const query = new URL(request.url).searchParams
    const report = query.get('report')
    if (!report || !/^[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}$/.test(report)) {
      return json(400, { error: 'Invalid report' })
    }
    const token = /^Bearer (\S+)$/i.exec(request.headers.get('Authorization') ?? '')?.[1]
    if (!token) return json(401, { error: 'Sign in required' })

    try {
      const status = await access(token, report, upload)
      if (status !== 200) return json(status, { error: 'Screenshot access denied' })
      if (upload) {
        const contentType = request.headers.get('Content-Type')
        const ext = extension(contentType)
        if (!ext || !contentType) return json(415, { error: 'Unsupported screenshot type' })
        if (Number(request.headers.get('Content-Length')) > maxBytes) {
          return json(413, { error: 'Screenshot exceeds 5 MiB' })
        }
        const image = await readImage(request.body)
        if (!image) return json(413, { error: 'Missing or oversized screenshot' })
        if (!hasImageSignature(image, ext)) return json(415, { error: 'Invalid screenshot signature' })
        const headers = new Headers({ 'Content-Type': contentType, 'If-None-Match': '*' })
        const saved = await object(report, { method: 'PUT', headers, body: image })
        if (!saved.ok && saved.status !== 412) throw new Error('R2 upload failed')
        await saved.body?.cancel()
        return json(200, { present: true })
      }

      const metadata = query.get('metadata') === '1'
      const stored = await object(report, { method: metadata ? 'HEAD' : 'GET' })
      if (stored.status === 404) {
        await stored.body?.cancel()
        return metadata ? json(200, { present: false }) : json(404, { error: 'Screenshot unavailable' })
      }
      const ext = extension(stored.headers.get('Content-Type'))
      if (!stored.ok || !ext) {
        await stored.body?.cancel()
        throw new Error('R2 read failed')
      }
      if (metadata) return json(200, { present: true })
      return new Response(stored.body, {
        headers: {
          ...cors,
          'Content-Type': 'application/octet-stream',
          'Content-Disposition': `attachment; filename="screenshot.${ext}"`,
        },
      })
    } catch {
      return json(503, { error: 'Screenshot service unavailable' })
    }
  }
}
