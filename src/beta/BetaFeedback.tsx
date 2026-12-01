import { useEffect, useState, type FormEvent } from 'react'
import { clearAppFeedbackContext, getAppFeedbackContext } from './appFeedbackContext'
import { useSiteLocale } from '../SiteLocale'
import {
  createReport, listReports, readReportDetails, reportPageSize, screenshotDownload,
  uploadScreenshot, validScreenshot, type Report, type ReportKind,
} from './reportApi'

export default function BetaFeedback({ userId }: { userId: string }) {
  const { tr } = useSiteLocale()
  const [reports, setReports] = useState<Report[]>([])
  const [page, setPage] = useState(0)
  const [more, setMore] = useState(false)
  const [refresh, setRefresh] = useState(0)
  const [loading, setLoading] = useState(true)
  const [loadFailed, setLoadFailed] = useState(false)
  const [kind, setKind] = useState<ReportKind>('bug')
  const [title, setTitle] = useState('')
  const [description, setDescription] = useState('')
  const [deviceInfo, setDeviceInfo] = useState(getAppFeedbackContext)
  const [includeDevice, setIncludeDevice] = useState(false)
  const deviceSuffix = includeDevice && deviceInfo ? '\n\n' + tr('Enhetsuppgifter', 'Device information') + ': ' + deviceInfo : ''
  const descriptionLimit = 5000 - deviceSuffix.length
  const [file, setFile] = useState<File | null>(null)
  const [fileInputKey, setFileInputKey] = useState(0)
  const [draftId, setDraftId] = useState<string | null>(null)
  const [pendingUpload, setPendingUpload] = useState<{ reportId: string; file: File } | null>(null)
  const [submitting, setSubmitting] = useState(false)
  const [submitStatus, setSubmitStatus] = useState<'ready' | 'invalidFile' | 'failed' | 'partial' | 'sent'>('ready')
  const statuses = {
    open: tr('Öppen', 'Open'),
    in_progress: tr('Pågår', 'In progress'),
    resolved: tr('Löst', 'Resolved'),
    closed: tr('Stängd', 'Closed'),
  }

  useEffect(() => {
    let active = true
    setLoading(true)
    setLoadFailed(false)
    void listReports(userId, page * reportPageSize).then(({ data, error }) => {
      if (!active) return
      if (error) throw error
      setReports(data)
      setMore(data.length === reportPageSize)
    }).catch(() => {
      if (active) {
        setReports([])
        setLoadFailed(true)
      }
    }).finally(() => { if (active) setLoading(false) })
    return () => { active = false }
  }, [userId, page, refresh])

  async function finishUpload(upload: NonNullable<typeof pendingUpload>) {
    try {
      await uploadScreenshot(upload.reportId, upload.file)
      setPendingUpload(null)
      setSubmitStatus('sent')
      setRefresh(value => value + 1)
    } catch {
      setPendingUpload(upload)
      setSubmitStatus('partial')
    }
  }

  async function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault()
    if (submitting || pendingUpload || !title.trim() || !description.trim() || description.length > descriptionLimit) return
    if (file && !validScreenshot(file)) {
      setSubmitStatus('invalidFile')
      return
    }
    const reportId = draftId ?? crypto.randomUUID()
    setDraftId(reportId)
    setSubmitting(true)
    setSubmitStatus('ready')
    try {
      await createReport(reportId, kind, title, description.trim() + deviceSuffix)
      clearAppFeedbackContext()
      setDeviceInfo('')
      setIncludeDevice(false)
      setDraftId(null)
      setTitle('')
      setDescription('')
      setFile(null)
      setFileInputKey(value => value + 1)
      setPage(0)
      setRefresh(value => value + 1)
      if (file) await finishUpload({ reportId, file })
      else setSubmitStatus('sent')
    } catch {
      setSubmitStatus('failed')
    } finally {
      setSubmitting(false)
    }
  }

  async function retryUpload() {
    if (!pendingUpload || submitting) return
    setSubmitting(true)
    try {
      await finishUpload(pendingUpload)
    } finally {
      setSubmitting(false)
    }
  }

  return <section className="wolf-beta-panel">
    <h2>{tr('Felrapporter och feedback', 'Bug reports and feedback')}</h2>
    <form className="wolf-beta-report-form" onSubmit={event => void submit(event)}>
      <label>{tr('Typ', 'Type')}
        <select disabled={submitting} value={kind} onChange={event => {
          setKind(event.currentTarget.value === 'bug' ? 'bug' : 'feedback')
          setDraftId(null)
        }}>
          <option value="bug">{tr('Felrapport', 'Bug report')}</option>
          <option value="feedback">Feedback</option>
        </select>
      </label>
      <label>{tr('Rubrik', 'Title')}
        <input disabled={submitting} required maxLength={120} value={title} onChange={event => {
          setTitle(event.currentTarget.value)
          setDraftId(null)
        }} />
      </label>
      <label>{tr('Beskrivning', 'Description')}
        <textarea disabled={submitting} required maxLength={descriptionLimit} rows={5} value={description} onChange={event => {
          setDescription(event.currentTarget.value)
          setDraftId(null)
        }} />
      </label>
      {deviceInfo && <div>
        <label><input type="checkbox" checked={includeDevice} disabled={submitting} onChange={event => {
          setIncludeDevice(event.currentTarget.checked)
          setDraftId(null)
        }} /> {tr('Bifoga enhetsuppgifter från appen', 'Include device information from the app')}</label>
        <p>{deviceInfo}</p>
        {description.length > descriptionLimit && <p role="alert">
          {tr('Korta beskrivningen eller avmarkera enhetsuppgifterna.', 'Shorten the description or uncheck device information.')}
        </p>}
      </div>}
      <label>{tr('Skärmbild (valfritt, högst 5 MB)', 'Screenshot (optional, up to 5 MB)')}
        <input disabled={submitting} key={fileInputKey} type="file" accept="image/png,image/jpeg,image/webp"
          onChange={event => setFile(event.currentTarget.files?.[0] ?? null)} />
      </label>
      <button className="wolf-beta-button" disabled={submitting || !!pendingUpload || description.length > descriptionLimit} type="submit">
        {submitting ? tr('Skickar…', 'Submitting…') : tr('Skicka rapport', 'Submit report')}
      </button>
    </form>
    {submitStatus === 'sent' && <p role="status">{tr('Rapporten har skickats.', 'Report submitted.')}</p>}
    {submitStatus === 'failed' && <p role="alert">{tr('Rapporten kunde inte skickas. Försök igen.', 'Could not submit the report. Try again.')}</p>}
    {submitStatus === 'invalidFile' && <p role="alert">{tr('Välj en PNG-, JPEG- eller WebP-bild på högst 5 MB.', 'Choose a PNG, JPEG, or WebP image up to 5 MB.')}</p>}
    {pendingUpload && <div className="wolf-beta-entry">
      <p role="alert">{tr('Rapporten sparades. Skärmbilden kunde inte laddas upp.', 'The report was saved. The screenshot could not be uploaded.')}</p>
      <div className="wolf-beta-actions">
        <button type="button" disabled={submitting} onClick={() => void retryUpload()}>{tr('Försök igen', 'Retry upload')}</button>
        <button type="button" disabled={submitting} onClick={() => {
          setPendingUpload(null)
          setSubmitStatus('sent')
        }}>{tr('Fortsätt utan bild', 'Continue without screenshot')}</button>
      </div>
    </div>}
    <h3>{tr('Mina rapporter', 'My reports')}</h3>
    <button type="button" className="wolf-beta-button" disabled={loading} onClick={() => setRefresh(value => value + 1)}>
      {tr('Uppdatera rapporter', 'Refresh reports')}
    </button>
    {loading ? <p role="status">{tr('Hämtar rapporter…', 'Loading reports…')}</p>
      : loadFailed ? <p role="alert">{tr('Rapporterna kunde inte hämtas.', 'Reports could not be loaded.')}</p>
      : reports.length === 0 ? <p>{tr('Inga rapporter på den här sidan.', 'No reports on this page.')}</p>
      : reports.map(report => <ReportDetails key={report.id} report={report} status={statuses[report.status]} />)}
    <div className="wolf-beta-actions">
      {page > 0 && <button type="button" disabled={loading} onClick={() => setPage(value => value - 1)}>{tr('Nyare', 'Newer')}</button>}
      {more && <button type="button" disabled={loading} onClick={() => setPage(value => value + 1)}>{tr('Äldre', 'Older')}</button>}
    </div>
  </section>
}

function ReportDetails({ report, status }: { report: Report; status: string }) {
  const { tr, language } = useSiteLocale()
  const [details, setDetails] = useState<Awaited<ReturnType<typeof readReportDetails>> | null>(null)
  const [loading, setLoading] = useState(false)
  const [failed, setFailed] = useState(false)
  const [downloading, setDownloading] = useState(false)
  const [downloadFailed, setDownloadFailed] = useState(false)
  const [replyPage, setReplyPage] = useState(0)

  async function load(page = replyPage) {
    setLoading(true)
    setFailed(false)
    try {
      setDetails(await readReportDetails(report.id, page * reportPageSize))
      setReplyPage(page)
    } catch {
      setDetails(null)
      setFailed(true)
    } finally {
      setLoading(false)
    }
  }

  async function download() {
    setDownloading(true)
    setDownloadFailed(false)
    try {
      await screenshotDownload(report.id)
    } catch {
      setDownloadFailed(true)
    } finally {
      setDownloading(false)
    }
  }

  return <details className="wolf-beta-entry" onToggle={event => {
    if (event.currentTarget.open && !details && !loading && !failed) void load()
  }}>
    <summary>{report.title} · {status} · {new Date(report.created_at).toLocaleDateString(language)}</summary>
    <p className="wolf-beta-report-text">{report.description}</p>
    <h4>{tr('Svar', 'Replies')}</h4>
    {loading && <p role="status">{tr('Hämtar svar och bilagor…', 'Loading replies and attachments…')}</p>}
    {failed && <p role="alert">{tr('Svar och bilagor kunde inte hämtas.', 'Could not load replies and attachments.')}</p>}
    {details && <>
      {details.replies.length === 0 && <p>{tr('Inga svar ännu.', 'No replies yet.')}</p>}
      {details.replies.map(reply => <article key={reply.id}>
        <time dateTime={reply.created_at}>{new Date(reply.created_at).toLocaleString(language)}</time>
        <p className="wolf-beta-report-text">{reply.message}</p>
      </article>)}
      <div className="wolf-beta-actions">
        {replyPage > 0 && <button type="button" disabled={loading} onClick={() => void load(replyPage - 1)}>{tr('Nyare svar', 'Newer replies')}</button>}
        {details.replies.length === reportPageSize && <button type="button" disabled={loading} onClick={() => void load(replyPage + 1)}>{tr('Äldre svar', 'Older replies')}</button>}
      </div>
      {details.screenshot && <button type="button" className="wolf-beta-button"
        disabled={downloading} onClick={() => void download()}>
        {tr('Ladda ner skärmbild', 'Download screenshot')}
      </button>}
      {details.screenshotFailed && <p role="alert">{tr('Skärmbilden kunde inte kontrolleras.', 'Could not check for a screenshot.')}</p>}
    </>}
    {failed && <button type="button" className="wolf-beta-button" onClick={() => void load()}>{tr('Försök igen', 'Try again')}</button>}
    {downloadFailed && <p role="alert">{tr('Bilagan kunde inte laddas ner.', 'Could not download the attachment.')}</p>}
  </details>
}
