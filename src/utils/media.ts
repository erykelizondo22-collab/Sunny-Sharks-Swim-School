// Image upload helper for the public site-media bucket (owner only; enforced by storage RLS).
// Uploads go straight from the browser to Supabase Storage, so no Edge Function has to be deployed.
import { supabase } from '@/utils/supabase'

const FN_URL = `${import.meta.env.VITE_SUPABASE_URL}/functions/v1/upload-media`

const BROWSER_OK = ['image/jpeg', 'image/png', 'image/webp', 'image/gif']
const MAX_BYTES = 10 * 1024 * 1024

const extFor = (type: string) => ({ 'image/jpeg': 'jpg', 'image/png': 'png', 'image/webp': 'webp', 'image/gif': 'gif' } as Record<string, string>)[type] ?? 'jpg'

export function siteImageUrl(path: string | null | undefined): string {
  return path ? supabase.storage.from('site-media').getPublicUrl(path).data.publicUrl : ''
}

/** Decode, orient and (if needed) shrink a photo so every browser can show it and pages load fast. */
export async function prepareImage(file: File, maxDim = 2000): Promise<{ blob: Blob; type: string }> {
  if (!file.type.startsWith('image/') && !/\.(heic|heif|jpe?g|png|webp|gif)$/i.test(file.name)) {
    throw new Error('That file isn’t an image.')
  }
  let bmp: ImageBitmap
  try {
    bmp = await createImageBitmap(file)
  } catch {
    throw new Error('This browser can’t read that photo. iPhone “HEIC” photos are a common cause — export or screenshot it as JPG or PNG, then try again.')
  }
  const scale = Math.min(1, maxDim / Math.max(bmp.width, bmp.height))
  const small = file.size <= 3 * 1024 * 1024
  const keepOriginal = BROWSER_OK.includes(file.type) && ((scale === 1 && small) || (file.type === 'image/gif' && file.size <= MAX_BYTES))
  if (keepOriginal) { bmp.close(); return { blob: file, type: file.type } }

  const canvas = document.createElement('canvas')
  canvas.width = Math.max(1, Math.round(bmp.width * scale))
  canvas.height = Math.max(1, Math.round(bmp.height * scale))
  const ctx = canvas.getContext('2d')
  if (!ctx) throw new Error('Could not process the image in this browser.')
  const type = file.type === 'image/png' ? 'image/png' : 'image/jpeg' // PNG keeps transparency (logos)
  if (type === 'image/jpeg') { ctx.fillStyle = '#fff'; ctx.fillRect(0, 0, canvas.width, canvas.height) }
  ctx.drawImage(bmp, 0, 0, canvas.width, canvas.height)
  bmp.close()
  const blob = await new Promise<Blob | null>((res) => canvas.toBlob(res, type, 0.86))
  if (!blob) throw new Error('Could not process the image in this browser.')
  if (blob.size > MAX_BYTES) throw new Error('That image is still over 10 MB after shrinking. Please choose a smaller one.')
  return { blob, type }
}

export const RLS_FIX_HINT =
  'Storage rejected the upload because of a security rule. Either this account’s role isn’t “owner”, or the storage rule is missing. Click “Check upload setup” on the Media page — it tells you exactly which, and the README has the one-time SQL fix (supabase/fix_photo_uploads.sql).'

const isRls = (m: string) => /row-level security|not authorized|unauthorized|forbidden|403|violates/i.test(m)

function friendly(message: string): string {
  if (/bucket not found/i.test(message)) return 'The “site-media” storage bucket doesn’t exist yet. In Supabase, run supabase/fix_photo_uploads.sql (or create a public bucket named site-media), then try again.'
  if (isRls(message)) return RLS_FIX_HINT
  if (/mime|not supported|invalid.*type/i.test(message)) return 'That image type isn’t allowed. Use JPG, PNG, WebP or GIF.'
  if (/too large|exceeded|payload|size/i.test(message)) return 'That image is too large. Please choose a smaller one.'
  return message
}

/** Fallback route: the upload-media Edge Function checks you are the owner, then stores the file with admin rights. */
async function uploadViaFunction(blob: Blob, type: string, folder: string): Promise<string> {
  const { data: { session } } = await supabase.auth.getSession()
  const fd = new FormData()
  fd.append('file', new File([blob], `upload.${extFor(type)}`, { type }))
  fd.append('folder', folder)
  const res = await fetch(FN_URL, {
    method: 'POST',
    headers: { apikey: import.meta.env.VITE_SUPABASE_ANON_KEY, Authorization: `Bearer ${session?.access_token ?? ''}` },
    body: fd,
  })
  const json = await res.json().catch(() => ({}))
  if (!res.ok || !json.success) throw new Error(json.error ?? `Upload service returned ${res.status}`)
  return json.data.path as string
}

/** Upload an image into site-media/<folder>/ and return its storage path. */
export async function uploadSiteImage(file: File, folder: string): Promise<string> {
  const { blob, type } = await prepareImage(file)
  const path = `${folder}/${crypto.randomUUID()}.${extFor(type)}`
  const { error } = await supabase.storage.from('site-media').upload(path, blob, { contentType: type, upsert: false, cacheControl: '31536000' })
  if (!error) return path
  if (!isRls(error.message)) throw new Error(friendly(error.message))
  // The storage rule rejected it — try the server-side route before giving up
  try { return await uploadViaFunction(blob, type, folder) }
  catch (fnErr) {
    const m = fnErr instanceof Error ? fnErr.message : ''
    if (/forbidden|unauthorized/i.test(m)) throw new Error('Only the owner account can upload. Your account’s role isn’t “owner” — see the README to promote it.')
    throw new Error(RLS_FIX_HINT)
  }
}

export interface CheckStep { ok: boolean; label: string; detail: string }

/** Step-by-step test of the upload setup, so the exact cause of a failure is visible. */
export async function diagnoseUploads(role: string, userId: string | undefined): Promise<CheckStep[]> {
  const steps: CheckStep[] = []
  steps.push(userId
    ? { ok: true, label: 'Signed in', detail: 'You are signed in.' }
    : { ok: false, label: 'Signed in', detail: 'You are not signed in. Log out and back in.' })

  steps.push(role === 'owner'
    ? { ok: true, label: 'Owner account', detail: 'This account’s role is “owner”.' }
    : { ok: false, label: 'Owner account', detail: `This account’s role is “${role}”, not “owner”. Only owners can upload. Run in the Supabase SQL editor:  UPDATE public.profiles SET role = 'owner' WHERE email = 'YOUR-LOGIN-EMAIL';  then refresh.` })

  const listed = await supabase.storage.from('site-media').list('', { limit: 1 })
  steps.push(listed.error
    ? { ok: false, label: 'Storage bucket', detail: /not found/i.test(listed.error.message) ? 'The “site-media” bucket doesn’t exist. Run supabase/fix_photo_uploads.sql, or create a public bucket with that name.' : `Could not read the bucket: ${listed.error.message}` }
    : { ok: true, label: 'Storage bucket', detail: 'The “site-media” bucket exists.' })

  // 1×1 transparent PNG, written to a scratch path and removed again
  const png = Uint8Array.from(atob('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg=='), (c) => c.charCodeAt(0))
  const scratch = `_check/${crypto.randomUUID()}.png`
  const up = await supabase.storage.from('site-media').upload(scratch, new Blob([png], { type: 'image/png' }), { contentType: 'image/png' })
  if (up.error) {
    steps.push({ ok: false, label: 'Direct upload', detail: isRls(up.error.message)
      ? 'Rejected by the storage security rule. Run supabase/fix_photo_uploads.sql in the Supabase SQL editor (or add the policy in Dashboard → Storage → Policies — see the README). Uploads still work through the upload-media function if you deploy it.'
      : up.error.message })
  } else {
    await supabase.storage.from('site-media').remove([scratch])
    steps.push({ ok: true, label: 'Direct upload', detail: 'A test upload worked and was cleaned up.' })
  }

  const row = await supabase.from('site_media').select('id', { count: 'exact', head: true })
  steps.push(row.error
    ? { ok: false, label: 'Media table', detail: row.error.message }
    : { ok: true, label: 'Media table', detail: 'The media table is readable.' })
  return steps
}

export async function removeSiteImage(path: string | null | undefined) {
  if (path) await supabase.storage.from('site-media').remove([path]).catch(() => {})
}
