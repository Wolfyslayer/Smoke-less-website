import { deliver, type Job } from './delivery.ts'

const job: Job = { id: 1, lease: 'lease', token: 'ExpoPushToken[abc123]', report_id: 'report-id',
  kind: 'report', state: 'send', ticket: null }
const assert = (ok: unknown) => { if (!ok) throw new Error('Unexpected push delivery') }

Deno.test('sends a generic notification and records the ticket', async () => {
  const result = await deliver(job, 'test', async (url, request) => {
    assert(String(url).endsWith('/send'))
    const body = JSON.parse(String(request?.body))
    assert(body.to === job.token && body.data.reportId === job.report_id)
    assert(Object.keys(body.data).sort().join() === 'kind,reportId')
    assert(body.body === 'Ny aktivitet / New activity')
    return Response.json({ data: { status: 'ok', id: 'ticket' } })
  })
  assert(result.outcome === 'receipt' && result.ticket === 'ticket')
})

Deno.test('checks receipts and distinguishes invalid devices from retryable failures', async () => {
  const receipt: Job = { ...job, state: 'receipt', ticket: 'ticket' }
  const rejected = await deliver(receipt, 'test', async (url, request) => {
    assert(String(url).endsWith('/getReceipts'))
    assert(JSON.parse(String(request?.body)).ids[0] === 'ticket')
    return Response.json({ data: { ticket: { status: 'error', details: { error: 'DeviceNotRegistered' } } } })
  })
  assert(rejected.outcome === 'invalid_device')
  assert((await deliver(receipt, 'test', async () => Response.json({ data: {} }))).outcome === 'retry')
  assert((await deliver(receipt, 'test', async () => Response.json({ data: { ticket: { status: 'ok' } } }))).outcome === 'done')
})
