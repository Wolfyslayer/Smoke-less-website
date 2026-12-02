import { createClient } from 'npm:@supabase/supabase-js@2.120.0'
import { deliver, type Job } from './delivery.ts'

async function authorized(supplied: string, expected: string) {
  const hash = async (value: string) => new Uint8Array(await crypto.subtle.digest('SHA-256', new TextEncoder().encode(value)))
  const [lhs, rhs] = await Promise.all([hash(supplied), hash(expected)])
  return lhs.reduce((difference, byte, index) => difference | (byte ^ rhs[index]), 0) === 0
}

Deno.serve(async request => {
  if (request.method !== 'POST') return new Response(null, { status: 405 })
  const worker = Deno.env.get('CONSUMER_PUSH_WORKER_KEY')
  const expo = Deno.env.get('CONSUMER_EXPO_ACCESS_TOKEN')
  const url = Deno.env.get('SUPABASE_URL')
  const key = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')
  if (!worker || !expo || !url || !key) return new Response(null, { status: 503 })
  const token = request.headers.get('Authorization') ?? ''
  if (token.length > 512 || !await authorized(token, 'Bearer ' + worker)) return new Response(null, { status: 401 })

  const client = createClient(url, key, { auth: { persistSession: false, autoRefreshToken: false } })
  const { data, error } = await client.rpc('claim_beta_consumer_push')
  if (error) return new Response(null, { status: 503 })
  const results = await Promise.allSettled((data as Job[]).map(async job => {
    const { outcome, ticket } = await deliver(job, expo)
    const { error: completionError } = await client.rpc('finish_beta_consumer_push', {
      update_id: job.update_id, tester: job.tester, installation: job.installation,
      claim_id: job.claim_id, delivered_token: job.token, outcome, receipt_id: ticket ?? null,
    })
    if (completionError) throw completionError
  }))
  return Response.json({ processed: results.filter(result => result.status === 'fulfilled').length },
    { status: results.some(result => result.status === 'rejected') ? 503 : 200 })
})
