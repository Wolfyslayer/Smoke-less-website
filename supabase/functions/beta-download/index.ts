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
    const { data: path, error: lookupError } = await supabase.rpc('smoke_less_beta_download', { tester: user.id })
    if (lookupError) return reply(503, { error: 'Beta download unavailable' })
    if (!path) return reply(403, { error: 'No approved beta download available' })
    const { data, error } = await supabase.storage.from('smoke-less-beta')
      .createSignedUrl(path, 120, { download: 'SmokeLess-Preview.apk' })
    if (error || !data?.signedUrl) return reply(503, { error: 'Beta download unavailable' })
    return reply(200, { url: data.signedUrl })
  } catch {
    return reply(503, { error: 'Beta download unavailable' })
  }
})
