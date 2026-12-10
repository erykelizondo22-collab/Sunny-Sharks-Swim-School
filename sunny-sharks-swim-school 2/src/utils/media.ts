// Image upload helper for the public site-media bucket (owner only; enforced by storage RLS).
// Uploads go straight from the browser to Supabase Storage, so no Edge Function has to be deployed.
import { supabase } from '@/utils/supabase'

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

function friendly(message: string): string {
  if (/bucket not found/i.test(message)) return 'The “site-media” storage bucket doesn’t exist yet. In Supabase, run the migration 20260101000003_storage_bucket.sql (or create a public bucket named site-media), then try again.'
  if (/row-level security|not authorized|unauthorized|forbidden|403|jwt/i.test(message)) return 'Your account isn’t allowed to upload. Sign in with the owner account (its role must be “owner”).'
  if (/mime|not supported|invalid.*type/i.test(message)) return 'That image type isn’t allowed. Use JPG, PNG, WebP or GIF.'
  if (/too large|exceeded|payload|size/i.test(message)) return 'That image is too large. Please choose a smaller one.'
  return message
}

/** Upload an image into site-media/<folder>/ and return its storage path. */
export async function uploadSiteImage(file: File, folder: string): Promise<string> {
  const { blob, type } = await prepareImage(file)
  const path = `${folder}/${crypto.randomUUID()}.${extFor(type)}`
  const { error } = await supabase.storage.from('site-media').upload(path, blob, { contentType: type, upsert: false, cacheControl: '31536000' })
  if (error) throw new Error(friendly(error.message))
  return path
}

export async function removeSiteImage(path: string | null | undefined) {
  if (path) await supabase.storage.from('site-media').remove([path]).catch(() => {})
}
