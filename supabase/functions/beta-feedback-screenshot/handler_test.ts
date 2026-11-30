import { makeHandler, type Dependencies } from './handler.ts'

const endpoint = 'https://test.invalid/?report=123e4567-e89b-12d3-a456-426614174000'
const token = { Authorization: 'Bearer example' }
const png = Uint8Array.of(137, 80, 78, 71, 13, 10, 26, 10)
const assert = (ok: unknown) => { if (!ok) throw new Error('Unexpected screenshot response') }
const approved: Dependencies['access'] = async () => 200

Deno.test('rejects anonymous and denied requests before contacting R2', async () => {
  const handler = makeHandler({
    access: async () => 403,
    object: () => { throw new Error('R2 must not be contacted') },
  })
  assert((await handler(new Request(endpoint))).status === 401)
  assert((await handler(new Request(endpoint, { headers: token }))).status === 403)
})

Deno.test('validates type and size before a conditional R2 upload', async () => {
  let puts = 0
  const handler = makeHandler({
    access: async (_token, _report, upload) => upload ? 200 : 403,
    object: async (_report, init) => {
      assert(init.method === 'PUT')
      assert(new Headers(init.headers).get('If-None-Match') === '*')
      assert(new Headers(init.headers).get('Content-Type') === 'image/png')
      return new Response(null, { status: puts++ ? 412 : 200 })
    },
  })
  const upload = (body: BodyInit, type = 'image/png') => handler(new Request(endpoint, {
    method: 'PUT', headers: { ...token, 'Content-Type': type }, body,
  }))
  assert((await upload(png, 'text/html')).status === 415)
  assert((await upload('not a PNG')).status === 415)
  assert((await upload(new Uint8Array(5 * 1024 * 1024 + 1))).status === 413)
  assert((await upload(png)).status === 200)
  assert((await upload(png)).status === 200)
  assert(puts === 2)
})

Deno.test('checks presence without downloading and streams private attachments as binary', async () => {
  let method: string | undefined
  const handler = makeHandler({
    access: approved,
    object: async (_report, init) => {
      method = init.method
      return new Response(init.method === 'HEAD' ? null : png, { headers: { 'Content-Type': 'image/png' } })
    },
  })
  const metadata = await handler(new Request(endpoint + '&metadata=1', { headers: token }))
  assert(method === 'HEAD' && (await metadata.json()).present === true)
  const download = await handler(new Request(endpoint, { headers: token }))
  assert(method === 'GET' && download.headers.get('Content-Type') === 'application/octet-stream')
  assert(download.headers.get('Cache-Control') === 'no-store')
  assert(download.headers.get('Content-Disposition') === 'attachment; filename="screenshot.png"')
  assert(new Uint8Array(await download.arrayBuffer()).every((byte, index) => byte === png[index]))
})

Deno.test('reports missing objects and gateway failure separately', async () => {
  const missing = makeHandler({ access: approved, object: async () => new Response(null, { status: 404 }) })
  assert((await missing(new Request(endpoint + '&metadata=1', { headers: token })).then(r => r.json())).present === false)
  assert((await missing(new Request(endpoint, { headers: token }))).status === 404)

  const unavailable = makeHandler({ access: approved, object: async () => new Response(null, { status: 500 }) })
  assert((await unavailable(new Request(endpoint + '&metadata=1', { headers: token }))).status === 503)
})
