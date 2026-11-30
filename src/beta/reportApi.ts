import { supabase } from './client'

export type ReportKind = 'bug' | 'feedback'
export type ReportStatus = 'open' | 'in_progress' | 'resolved' | 'closed'
export type Report = {
  id: string
  kind: ReportKind
  title: string
  description: string
  status: ReportStatus
  created_at: string
}

const extensions = { 'image/png': 'png', 'image/jpeg': 'jpg', 'image/webp': 'webp' }
export const maxScreenshotBytes = 5 * 1024 * 1024
export const reportPageSize = 20

export function validScreenshot(file: File) {
  return file.size > 0 && file.size <= maxScreenshotBytes && Object.hasOwn(extensions, file.type)
}

export async function listReports(userId: string, first: number) {
  return supabase.from('beta_reports').select('id,kind,title,description,status,created_at').eq('reporter_id', userId)
    .order('created_at', { ascending: false }).order('id', { ascending: false })
    .range(first, first + reportPageSize - 1)
}

export async function createReport(id: string, kind: ReportKind, title: string, description: string) {
  const record = { id, kind, title: title.trim(), description: description.trim() }
  const { error } = await supabase.from('beta_reports').insert(record)
  if (error) {
    const { data, error: lookupError } = await supabase.from('beta_reports').select('id')
      .match(record).maybeSingle()
    if (lookupError || !data) throw error
  }
}

function screenshotEndpoint(reportId: string) {
  return `beta-feedback-screenshot?report=${encodeURIComponent(reportId)}`
}

export async function uploadScreenshot(reportId: string, file: File) {
  if (!validScreenshot(file)) throw new Error('Invalid screenshot')
  const { error } = await supabase.functions.invoke(screenshotEndpoint(reportId), {
    method: 'PUT', body: file, headers: { 'Content-Type': file.type },
  })
  if (error) throw error
}

export async function readReportDetails(reportId: string, firstReply: number) {
  const [replies, screenshot] = await Promise.all([
    supabase.from('beta_report_replies').select('id,message,created_at')
      .eq('report_id', reportId).order('created_at', { ascending: false }).order('id', { ascending: false })
      .range(firstReply, firstReply + reportPageSize - 1),
    supabase.functions.invoke<{ present: boolean }>(screenshotEndpoint(reportId) + '&metadata=1', { method: 'GET' }),
  ])
  if (replies.error) throw replies.error
  return { replies: replies.data, screenshot: screenshot.data?.present === true, screenshotFailed: !!screenshot.error }
}

export async function screenshotDownload(reportId: string) {
  const { data, error, response } = await supabase.functions.invoke<Blob>(screenshotEndpoint(reportId), { method: 'GET' })
  if (error || !(data instanceof Blob)) throw error ?? new Error('Screenshot unavailable')
  const filename = /^attachment; filename="(screenshot\.(?:png|jpg|webp))"$/.exec(
    response?.headers.get('Content-Disposition') ?? '',
  )?.[1] ?? 'screenshot'
  const url = URL.createObjectURL(data)
  const link = document.createElement('a')
  link.href = url
  link.download = filename
  document.body.appendChild(link)
  link.click()
  link.remove()
  window.setTimeout(() => URL.revokeObjectURL(url), 1000)
}
