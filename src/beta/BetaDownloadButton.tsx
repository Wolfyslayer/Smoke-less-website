import { useState } from 'react'
import { useSiteLocale } from '../SiteLocale'
import { supabase } from './client'

export function BetaDownloadButton({className, disabled=false}: {className: string; disabled?: boolean}) {
  const {tr}=useSiteLocale()
  const [busy,setBusy]=useState(false)
  const [error,setError]=useState('')

  async function downloadBeta() {
    if (busy) return
    setBusy(true)
    setError('')
    try {
      const { data, error: downloadError } = await supabase.functions.invoke<{url: string}>('beta-download', {
        body: {},
      })
      if (downloadError || !data?.url) throw Error('Beta download unavailable')
      const target = new URL(data.url)
      if (!/^https:\/\/[a-f0-9]{32}(?:\.eu|\.fedramp)?\.r2\.cloudflarestorage\.com$/.test(target.origin) ||
          !/^\/smoke-less-beta\/preview\/[1-9]\d*\/[a-f0-9]{64}\.apk$/.test(target.pathname) ||
          !target.searchParams.has('X-Amz-Signature')) {
        throw Error('Unexpected download URL')
      }
      window.location.assign(target.href)
    } catch {
      setError(tr('Ingen beta-APK är tillgänglig för ditt konto just nu.','No beta APK is available for your account right now.'))
    } finally {
      setBusy(false)
    }
  }
  return <>
    <button className={className} type="button" onClick={()=>void downloadBeta()} disabled={disabled||busy}>
      {busy?tr('Förbereder nedladdning…','Preparing download…'):tr('Ladda ner Android-beta','Download Android beta')}
    </button>
    {error&&<p role="alert">{error}</p>}
  </>
}
