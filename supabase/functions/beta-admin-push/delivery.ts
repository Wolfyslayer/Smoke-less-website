export type Job = { id: number; lease: string; token: string; report_id: string | null;
  kind: 'report' | 'application'; state: 'send' | 'receipt'; ticket: string | null }
type Result = { status?: string; id?: string; details?: { error?: string } }
type Outcome = 'receipt' | 'done' | 'failed' | 'retry' | 'invalid_device'

export async function deliver(job: Job, expoAccess: string, send = fetch): Promise<{ outcome: Outcome; ticket?: string }> {
  const receipt = job.state === 'receipt'
  const response = await send('https://exp.host/--/api/v2/push/' + (receipt ? 'getReceipts' : 'send'), {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', Authorization: 'Bearer ' + expoAccess },
    body: JSON.stringify(receipt ? { ids: [job.ticket] } : {
      to: job.token,
      title: 'Smoke Less Admin',
      body: 'Ny aktivitet / New activity',
      channelId: 'admin-activity',
      data: { kind: job.kind, reportId: job.report_id },
    }),
    signal: AbortSignal.timeout(8_000),
  })
  if (!response.ok) return { outcome: 'retry' }
  const payload = await response.json() as { data?: Result | Record<string, Result> }
  const data = receipt ? (payload.data as Record<string, Result> | undefined)?.[job.ticket ?? ''] : payload.data as Result | undefined
  if (!data) return { outcome: 'retry' }
  if (data.status === 'ok') {
    return receipt ? { outcome: 'done' } : data.id ? { outcome: 'receipt', ticket: data.id } : { outcome: 'retry' }
  }
  if (data.details?.error === 'DeviceNotRegistered') return { outcome: 'invalid_device' }
  if (data.details?.error === 'MessageTooBig') return { outcome: 'failed' }
  return { outcome: 'retry' }
}
