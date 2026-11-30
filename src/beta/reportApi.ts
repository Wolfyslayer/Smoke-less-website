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

const bucket = supabase.storage.from('beta-report-screenshots')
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

export async function uploadScreenshot(reportId: string, objectId: string, file: File) {
  if (!validScreenshot(file)) throw new Error('Invalid screenshot')
  const extension = extensions[file.type as keyof typeof extensions]
  const fileName = `${objectId}.${extension}`
  const { error } = await bucket.upload(`${reportId}/${fileName}`, file, { upsert: false, contentType: file.type })
  if (error) {
    // A timed-out request may have completed. Check the exact object before asking for a retry.
    const { data, error: listError } = await bucket.list(reportId, { search: fileName, limit: 1 })
    if (listError || !data?.some(item => item.name === fileName)) throw error
  }
}

export async function readReportDetails(reportId: string, firstReply: number) {
  const [replies, files] = await Promise.all([
    supabase.from('beta_report_replies').select('id,message,created_at')
      .eq('report_id', reportId).order('created_at', { ascending: false }).order('id', { ascending: false })
      .range(firstReply, firstReply + reportPageSize - 1),
    bucket.list(reportId, { limit: 100 }),
  ])
  if (replies.error || files.error) throw replies.error ?? files.error
  return { replies: replies.data, files: files.data.map(file => file.name) }
}

export async function screenshotDownload(reportId: string, file: string, objectName: string) {
  const { data, error } = await bucket.createSignedUrl(`${reportId}/${file}`, 60, { download: objectName })
  if (error || !data?.signedUrl) throw error ?? new Error('Missing download link')
  return data.signedUrl
}
