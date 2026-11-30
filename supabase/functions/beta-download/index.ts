import { AwsClient } from 'npm:aws4fetch@1.0.20'
import { createClient } from 'npm:@supabase/supabase-js@2.57.0'

const origin = 'https://wolfyslayer.online'
const headers = {
  'Access-Control-Allow-Origin': origin,
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
  'Cache-Control': 'no-store',
  Vary: 'Origin',
}

function reply(status: number, body: Record<string, string>) {
  return Response.json(body, { status, headers })
}

Deno.serve(async request => {
  if (request.method === 'OPTIONS') return new Response(null, { status: 204, headers })
  if (request.method !== 'POST') return reply(405, { error: 'Method not allowed' })
  const token = /^Bearer (\S+)$/i.exec(request.headers.get('Authorization') ?? '')?.[1]
  if (!token) return reply(401, { error: 'Sign in required' })

  const url = Deno.env.get('SUPABASE_URL')
  const key = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')
  if (!url || !key) return reply(503, { error: 'Beta download unavailable' })

  try {
    const supabase = createClient(url, key, { auth: { persistSession: false, autoRefreshToken: false } })
    const { data: { user }, error: userError } = await supabase.auth.getUser(token)
    if (userError || !user) return reply(401, { error: 'Sign in required' })
    const { data: path, error: lookupError } = await supabase.rpc('smoke_less_beta_r2_download', { tester: user.id })
    if (lookupError) return reply(503, { error: 'Beta download unavailable' })
    if (!path) return reply(403, { error: 'No approved beta download available' })
    const endpoint = Deno.env.get('R2_ENDPOINT')
    const accessKeyId = Deno.env.get('R2_ACCESS_KEY_ID')
    const secretAccessKey = Deno.env.get('R2_SECRET_ACCESS_KEY')
    if (!endpoint || !/^https:\/\/[a-f0-9]{32}(?:\.eu|\.fedramp)?\.r2\.cloudflarestorage\.com$/.test(endpoint) ||
        !accessKeyId || !secretAccessKey || !/^preview\/[1-9]\d*\/[a-f0-9]{64}\.apk$/.test(path)) {
      return reply(503, { error: 'Beta download unavailable' })
    }

    const target = new URL('/smoke-less-beta/' + path, endpoint)
    target.searchParams.set('X-Amz-Expires', '120')
    target.searchParams.set('response-content-disposition', 'attachment; filename="SmokeLess-Preview.apk"')
    const r2 = new AwsClient({ accessKeyId, secretAccessKey, service: 's3', region: 'auto' })
    const signed = await r2.sign(target.toString(), { method: 'GET', aws: { signQuery: true } })
    return reply(200, { url: signed.url })
  } catch {
    return reply(503, { error: 'Beta download unavailable' })
  }
})
