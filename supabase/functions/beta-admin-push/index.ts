import { createClient } from 'npm:@supabase/supabase-js@2.120.0'

import { deliver, type Job } from './delivery.ts'

async function sameSecret(supplied: string, expected: string) {
  const sha256 = async (value: string) => new Uint8Array(await crypto.subtle.digest('SHA-256', new TextEncoder().encode(value)))
  const [lhs, rhs] = await Promise.all([sha256(supplied), sha256(expected)])
  return lhs.reduce((difference, byte, index) => difference | (byte ^ rhs[index]), 0) === 0
}

Deno.serve(async request => {
  if (request.method !== 'POST') return new Response(null, { status: 405 })
  const workerSecret = Deno.env.get('ADMIN_PUSH_WORKER_KEY')
  const expoAccess = Deno.env.get('EXPO_ACCESS_TOKEN')
  const url = Deno.env.get('SUPABASE_URL')
  const key = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')
  if (!workerSecret || !expoAccess || !url || !key) return new Response(null, { status: 503 })
  const token = request.headers.get('Authorization') ?? ''
  if (token.length > 512 || !await sameSecret(token, 'Bearer ' + workerSecret)) return new Response(null, { status: 401 })

  const client = createClient(url, key, { auth: { persistSession: false, autoRefreshToken: false } })
  const { data, error } = await client.rpc('claim_beta_admin_push', { limit_rows: 10 })
  if (error) return new Response(null, { status: 503 })
  const results = await Promise.allSettled((data as Job[]).map(async job => {
    const { outcome, ticket } = await deliver(job, expoAccess).catch(() => ({ outcome: 'retry' as const, ticket: undefined }))
    const { error: completionError } = await client.rpc('complete_beta_admin_push', {
      job_id: job.id, job_lease: job.lease, delivered_token: job.token, outcome, expo_ticket: ticket ?? null,
    })
    if (completionError) throw completionError
  }))
  return Response.json({ processed: results.filter(result => result.status === 'fulfilled').length },
    { status: results.some(result => result.status === 'rejected') ? 503 : 200 })
})
