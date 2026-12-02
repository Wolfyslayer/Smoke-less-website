import { useEffect, useState } from 'react'
import { useSiteLocale } from '../SiteLocale'
import { supabase } from './client'

type Update = {
  id: string
  apk_build: number
  version: string
  notes: string
  published_at: string
}

export function BetaOtaChangelog() {
  const { tr, language } = useSiteLocale()
  const [updates, setUpdates] = useState<Update[]>([])
  const [status, setStatus] = useState<'loading' | 'ready' | 'error'>('loading')

  useEffect(() => {
    const controller = new AbortController()
    async function load() {
      try {
        const { data, error } = await supabase.from('beta_ota_changelog')
          .select('id,apk_build,version,notes,published_at')
          .order('published_at', { ascending: false }).limit(30)
          .abortSignal(controller.signal)
        if (error) throw error
        if (!controller.signal.aborted) {
          setUpdates(data ?? [])
          setStatus('ready')
        }
      } catch {
        if (!controller.signal.aborted) setStatus('error')
      }
    }
    void load()
    return () => controller.abort()
  }, [])

  const date = new Intl.DateTimeFormat(language === 'en' ? 'en-GB' : 'sv-SE', { dateStyle: 'medium' })
  return <section className="panel">
    <h2>{tr('Android-beta · trådlösa uppdateringar', 'Android beta · over-the-air updates')}</h2>
    {status === 'loading' && <p role="status">{tr('Hämtar versionshistorik…', 'Loading changelog…')}</p>}
    {status === 'error' && <p role="status">{tr('Versionshistoriken kunde inte hämtas.', 'Could not load the changelog.')}</p>}
    {status === 'ready' && updates.length === 0 && <p>{tr('Inga OTA-uppdateringar har publicerats ännu.', 'No OTA updates have been published yet.')}</p>}
    {updates.map(update => <article key={update.id}>
      <h3>{update.version} · {tr('Build', 'Build')} {update.apk_build}</h3>
      <time dateTime={update.published_at}>{date.format(new Date(update.published_at))}</time>
      <p style={{ whiteSpace: 'pre-wrap' }}>{update.notes}</p>
    </article>)}
  </section>
}
