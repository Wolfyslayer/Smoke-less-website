import { test } from 'node:test'
import assert from 'node:assert/strict'
import { deliver, type Job } from './delivery.ts'

const job: Job = { update_id: 'update', tester: 'tester', installation: 'installation', claim_id: 'lease', token: 'ExpoPushToken[test]', receipt_id: null }

test('a visible Expo notification only carries its public update identity', async () => {
  const result = await deliver(job, 'test', async (url, options) => {
    assert.equal(url, 'https://exp.host/--/api/v2/push/send')
    const body = JSON.parse(String(options?.body))
    assert.equal(body.channelId, 'smokeless-updates-v1')
    assert.deepEqual(body.data, { kind: 'preview-ota', updateId: 'update' })
    assert.equal(body.to, job.token)
    return Response.json({ data: { status: 'ok', id: 'ticket' } })
  })
  assert.deepEqual(result, { outcome: 'receipt', ticket: 'ticket' })
})

test('receipts support retry and invalid devices while uncertain sends stay terminal', async () => {
  const receiptJob = { ...job, receipt_id: 'ticket' }
  assert.deepEqual(await deliver(receiptJob, 'test', async () => Response.json({ data: {} })), { outcome: 'retry' })
  assert.deepEqual(await deliver(receiptJob, 'test', async () => Response.json({
    data: { ticket: { status: 'error', details: { error: 'DeviceNotRegistered' } } },
  })), { outcome: 'invalid_device' })
  assert.deepEqual(await deliver(job, 'test', async () => new Response(null, { status: 429 })), { outcome: 'retry' })
  assert.deepEqual(await deliver(job, 'test', async () => { throw Error('timeout') }), { outcome: 'failed' })
})
