export type Job = { update_id: string; tester: string; installation: string; claim_id: string; token: string; receipt_id: string | null }
type Result = { status?: string; id?: string; details?: { error?: string } }
type Outcome = 'receipt' | 'done' | 'failed' | 'retry' | 'invalid_device'

export async function deliver(job: Job, access: string, send = fetch): Promise<{ outcome: Outcome; ticket?: string }> {
  const receipt = job.receipt_id
  try {
    const response = await send('https://exp.host/--/api/v2/push/' + (receipt ? 'getReceipts' : 'send'), {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', Authorization: 'Bearer ' + access },
      body: JSON.stringify(receipt ? { ids: [receipt] } : {
        to: job.token,
        title: 'Smoke Less',
        body: 'En appuppdatering finns tillgänglig.',
        channelId: 'smokeless-updates-v1',
        ttl: 3600,
        data: { kind: 'preview-ota', updateId: job.update_id },
      }),
      signal: AbortSignal.timeout(8_000),
    })
    if (response.status === 429) return { outcome: 'retry' }
    if (!response.ok) return { outcome: receipt ? 'retry' : 'failed' }
    const payload = await response.json() as { data?: Result | Record<string, Result> }
    const result = receipt ? (payload.data as Record<string, Result> | undefined)?.[receipt] : payload.data as Result | undefined
    if (result?.details?.error === 'DeviceNotRegistered') return { outcome: 'invalid_device' }
    if (result?.status === 'ok') {
      if (receipt) return { outcome: 'done' }
      if (result.id) return { outcome: 'receipt', ticket: result.id }
    }
    return { outcome: receipt && !result ? 'retry' : 'failed' }
  } catch {
    // An ambiguous send may have reached Expo. Do not retry and duplicate it.
    return { outcome: receipt ? 'retry' : 'failed' }
  }
}
