import { AwsClient } from 'npm:aws4fetch@1.0.20'
import { createClient } from 'npm:@supabase/supabase-js@2.57.0'
import { makeHandler } from './handler.ts'

Deno.serve(makeHandler({
  async access(token, report, upload) {
    const url = Deno.env.get('SUPABASE_URL')
    const key = Deno.env.get('SUPABASE_ANON_KEY')
    if (!url || !key) throw new Error('Supabase is unconfigured')
    const client = createClient(url, key, {
      global: { headers: { Authorization: 'Bearer ' + token } },
      auth: { persistSession: false, autoRefreshToken: false },
    })
    const { data: { user }, error } = await client.auth.getUser(token)
    if (error || !user) return 401

    const query = client.from('beta_reports').select('id').eq('id', report)
    if (upload) query.eq('reporter_id', user.id)
    const { data, error: reportError } = await query.maybeSingle()
    if (reportError) throw reportError
    if (!data) return 403
    if (!upload) return 200

    const { data: approved, error: approvalError } = await client.rpc('has_approved_beta_access')
    if (approvalError) throw approvalError
    return approved === true ? 200 : 403
  },
  object(report, init) {
    const endpoint = Deno.env.get('R2_ENDPOINT')
    const accessKeyId = Deno.env.get('FEEDBACK_R2_ACCESS_KEY_ID')
    const secretAccessKey = Deno.env.get('FEEDBACK_R2_SECRET_ACCESS_KEY')
    if (!endpoint || !/^https:\/\/[a-f0-9]{32}(?:\.eu|\.fedramp)?\.r2\.cloudflarestorage\.com$/.test(endpoint) ||
        !accessKeyId || !secretAccessKey) throw new Error('Feedback R2 is unconfigured')
    const r2 = new AwsClient({ accessKeyId, secretAccessKey, service: 's3', region: 'auto', retries: 2 })
    const target = new URL('/smoke-less-feedback/reports/' + report + '/screenshot', endpoint)
    return r2.fetch(target, { ...init, signal: AbortSignal.timeout(15_000) })
  },
}))
