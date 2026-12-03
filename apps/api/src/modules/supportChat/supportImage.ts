import { createHash } from 'node:crypto';
import { SupportChatError } from './supportChat.js';

/**
 * Checks a picture a member attaches to a support message and removes what
 * it carries besides the picture.
 *
 * Only still JPEG, PNG and WebP pictures are accepted: the type comes from
 * the file's own bytes, never from what the client says, so a video or any
 * other file renamed as a picture is refused. Metadata is removed byte by
 * byte without decoding pixels: JPEG EXIF (camera, time, GPS position), XMP,
 * IPTC and comments; PNG text and EXIF chunks; WebP EXIF and XMP. A JPEG
 * keeps its EXIF orientation as a new 34-byte EXIF block, so a phone photo
 * still shows the right way up. Anything after the picture's end marker is
 * dropped.
 */

// The app shrinks a picture (longest side 1600 px) before sending; this is
// the server's own limit.
export const supportImageMaxBytes = 1024 * 1024;
export const supportImageMaxSide = 4096;
export type SupportImageContentType = 'image/jpeg' | 'image/png' | 'image/webp';
export const supportImageContentTypes: readonly SupportImageContentType[] = ['image/jpeg', 'image/png', 'image/webp'];
export type CleanSupportImage = {
  bytes: Buffer; contentType: SupportImageContentType; extension: 'jpg' | 'png' | 'webp';
  width: number; height: number; sha256: string;
};

const invalid = () => new SupportChatError('SUPPORT_IMAGE_INVALID', 400);
const checkSize = (width: number, height: number) => {
  if (!Number.isInteger(width) || !Number.isInteger(height) || width < 1 || height < 1 ||
      width > supportImageMaxSide || height > supportImageMaxSide) throw invalid();
};

// --- JPEG ------------------------------------------------------------------

// SOF markers that carry the frame size (not DHT C4, JPG C8 or DAC CC).
const isStartOfFrame = (marker: number) => marker >= 0xc0 && marker <= 0xcf && ![0xc4, 0xc8, 0xcc].includes(marker);
// Segments that describe how to decode the picture are kept; APPn and COM are
// metadata and dropped, except the colour profile (APP2 ICC_PROFILE) and
// Adobe's colour transform (APP14), which change how the picture looks.
const keepJpegSegment = (marker: number, payload: Buffer) => {
  if (marker === 0xe2) return payload.toString('latin1', 0, 12) === 'ICC_PROFILE\0';
  if (marker === 0xee) return payload.toString('latin1', 0, 5) === 'Adobe';
  return !(marker >= 0xe0 && marker <= 0xef) && marker !== 0xfe;
};

// The EXIF orientation (1-8) in an APP1 payload, if it has one.
const readExifOrientation = (payload: Buffer): number | undefined => {
  if (payload.length < 14 || payload.toString('latin1', 0, 6) !== 'Exif\0\0') return;
  const tiff = payload.subarray(6);
  const order = tiff.toString('latin1', 0, 2);
  if (order !== 'II' && order !== 'MM') return;
  const little = order === 'II';
  const u16 = (offset: number) => little ? tiff.readUInt16LE(offset) : tiff.readUInt16BE(offset);
  const u32 = (offset: number) => little ? tiff.readUInt32LE(offset) : tiff.readUInt32BE(offset);
  if (tiff.length < 8 || u16(2) !== 42) return;
  const ifd = u32(4);
  if (ifd + 2 > tiff.length) return;
  const count = u16(ifd);
  for (let entry = 0; entry < count; entry += 1) {
    const offset = ifd + 2 + entry * 12;
    if (offset + 12 > tiff.length) return;
    if (u16(offset) === 0x0112 && u16(offset + 2) === 3) {
      const value = u16(offset + 8);
      return value >= 1 && value <= 8 ? value : undefined;
    }
  }
  return;
};

// APP1 holding only the orientation: "Exif\0\0", a big-endian TIFF header
// and one IFD entry (tag 0x0112, SHORT, 1 value).
const orientationSegment = (orientation: number) => {
  const segment = Buffer.alloc(36);
  segment.writeUInt16BE(0xffe1, 0);
  segment.writeUInt16BE(34, 2);
  segment.write('Exif\0\0', 4, 'latin1');
  segment.write('MM', 10, 'latin1');
  segment.writeUInt16BE(42, 12);
  segment.writeUInt32BE(8, 14);
  segment.writeUInt16BE(1, 18);
  segment.writeUInt16BE(0x0112, 20);
  segment.writeUInt16BE(3, 22);
  segment.writeUInt32BE(1, 24);
  segment.writeUInt16BE(orientation, 28);
  segment.writeUInt32BE(0, 32);
  return segment;
};

const cleanJpeg = (data: Buffer) => {
  const parts: Buffer[] = [data.subarray(0, 2)];
  let offset = 2;
  let size: { width: number; height: number } | undefined;
  let orientation: number | undefined;
  let scans = 0;
  let ended = false;
  while (!ended) {
    if (offset + 2 > data.length || data[offset] !== 0xff) throw invalid();
    // Fill bytes before a marker are allowed.
    while (data[offset + 1] === 0xff) offset += 1;
    if (offset + 2 > data.length) throw invalid();
    const marker = data[offset + 1]!;
    if (marker === 0xd9) {
      if (scans === 0) throw invalid();
      parts.push(data.subarray(offset, offset + 2));
      ended = true;
      break;
    }
    // Restart markers and TEM stand alone; outside scan data they are invalid.
    if (marker === 0x00 || marker === 0x01 || marker === 0xd8 || (marker >= 0xd0 && marker <= 0xd7)) throw invalid();
    if (offset + 4 > data.length) throw invalid();
    const length = data.readUInt16BE(offset + 2);
    if (length < 2 || offset + 2 + length > data.length) throw invalid();
    const segment = data.subarray(offset, offset + 2 + length);
    const payload = segment.subarray(4);
    if (isStartOfFrame(marker)) {
      if (size || payload.length < 6) throw invalid();
      size = { height: payload.readUInt16BE(1), width: payload.readUInt16BE(3) };
      checkSize(size.width, size.height);
    }
    if (marker === 0xe1) orientation ??= readExifOrientation(payload);
    if (keepJpegSegment(marker, payload)) parts.push(segment);
    offset += 2 + length;
    if (marker !== 0xda) continue;
    if (!size) throw invalid();
    scans += 1;
    // Entropy-coded data runs until a marker other than a stuffed 0xFF00 or a
    // restart marker.
    const start = offset;
    while (offset + 1 < data.length) {
      if (data[offset] === 0xff) {
        const next = data[offset + 1]!;
        if (next !== 0x00 && next !== 0xff && !(next >= 0xd0 && next <= 0xd7)) break;
      }
      offset += 1;
    }
    if (offset + 1 >= data.length) throw invalid();
    parts.push(data.subarray(start, offset));
  }
  if (!size) throw invalid();
  if (orientation !== undefined && orientation !== 1) parts.splice(1, 0, orientationSegment(orientation));
  return { bytes: Buffer.concat(parts), ...size };
};

// --- PNG -------------------------------------------------------------------

const pngSignature = Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]);
// Chunks that change what the picture looks like. Text, EXIF, time and
// animation chunks (APNG keeps its default image) are dropped.
const keptPngChunks = new Set(['IHDR', 'PLTE', 'IDAT', 'IEND', 'tRNS', 'gAMA', 'cHRM', 'sRGB', 'iCCP', 'sBIT', 'bKGD', 'pHYs']);

const cleanPng = (data: Buffer) => {
  if (data.length < 57 || data.readUInt32BE(8) !== 13 || data.toString('latin1', 12, 16) !== 'IHDR') throw invalid();
  const width = data.readUInt32BE(16), height = data.readUInt32BE(20);
  checkSize(width, height);
  const parts: Buffer[] = [pngSignature];
  let offset = 8;
  let hasPixels = false;
  for (;;) {
    if (offset + 12 > data.length) throw invalid();
    const length = data.readUInt32BE(offset);
    const type = data.toString('latin1', offset + 4, offset + 8);
    if (!/^[A-Za-z]{4}$/.test(type) || length > data.length - offset - 12 || (type === 'IHDR' && offset !== 8)) throw invalid();
    if (type === 'IDAT' && length > 0) hasPixels = true;
    if (keptPngChunks.has(type)) parts.push(data.subarray(offset, offset + 12 + length));
    else if (type[0] === type[0]!.toUpperCase()) throw invalid(); // An unknown critical chunk.
    offset += 12 + length;
    if (type === 'IEND') break;
  }
  if (!hasPixels) throw invalid();
  return { bytes: Buffer.concat(parts), width, height };
};

// --- WebP ------------------------------------------------------------------

// Kept besides the picture itself: alpha and the colour profile. EXIF, XMP
// and unknown chunks are dropped; animation is refused.
const keptWebpChunks = new Set(['VP8 ', 'VP8L', 'VP8X', 'ALPH', 'ICCP']);

const cleanWebp = (data: Buffer) => {
  if (data.length < 20 || data.toString('latin1', 8, 12) !== 'WEBP') throw invalid();
  const riffEnd = 8 + data.readUInt32LE(4);
  if (riffEnd > data.length || riffEnd < 20) throw invalid();
  const chunks: Buffer[] = [];
  let size: { width: number; height: number } | undefined;
  let frames = 0;
  let extended: Buffer | undefined;
  let offset = 12;
  while (offset < riffEnd) {
    if (offset + 8 > riffEnd) throw invalid();
    const type = data.toString('latin1', offset, offset + 4);
    const length = data.readUInt32LE(offset + 4);
    const padded = length + (length % 2);
    if (offset + 8 + length > riffEnd) throw invalid();
    const body = data.subarray(offset + 8, offset + 8 + length);
    if (type === 'ANIM' || type === 'ANMF') throw invalid();
    if (type === 'VP8X') {
      if (offset !== 12 || length < 10 || (body[0]! & 0x02)) throw invalid();
      size = { width: body.readUIntLE(4, 3) + 1, height: body.readUIntLE(7, 3) + 1 };
    } else if (type === 'VP8 ') {
      frames += 1;
      if (length < 10 || body[3] !== 0x9d || body[4] !== 0x01 || body[5] !== 0x2a) throw invalid();
      size ??= { width: body.readUInt16LE(6) & 0x3fff, height: body.readUInt16LE(8) & 0x3fff };
    } else if (type === 'VP8L') {
      frames += 1;
      if (length < 5 || body[0] !== 0x2f) throw invalid();
      const bits = body.readUInt32LE(1);
      size ??= { width: (bits & 0x3fff) + 1, height: ((bits >>> 14) & 0x3fff) + 1 };
    }
    if (keptWebpChunks.has(type)) {
      const chunk = Buffer.from(data.subarray(offset, offset + 8 + padded));
      if (type === 'VP8X') extended = chunk;
      chunks.push(chunk);
    }
    offset += 8 + padded;
  }
  if (frames !== 1 || !size) throw invalid();
  checkSize(size.width, size.height);
  // Clear the EXIF (0x08) and XMP (0x04) flags of the dropped chunks.
  if (extended) extended[8] = extended[8]! & ~0x0c;
  const body = Buffer.concat(chunks);
  const header = Buffer.alloc(12);
  header.write('RIFF', 0, 'latin1');
  header.writeUInt32LE(4 + body.length, 4);
  header.write('WEBP', 8, 'latin1');
  return { bytes: Buffer.concat([header, body]), ...size };
};

/** Throws SupportChatError SUPPORT_IMAGE_INVALID (400) or SUPPORT_IMAGE_TOO_LARGE (413). */
export const readSupportImage = (input: Uint8Array): CleanSupportImage => {
  const data = Buffer.from(input.buffer, input.byteOffset, input.byteLength);
  if (data.length > supportImageMaxBytes) throw new SupportChatError('SUPPORT_IMAGE_TOO_LARGE', 413);
  if (data.length < 12) throw invalid();
  let cleaned: { bytes: Buffer; width: number; height: number };
  let contentType: SupportImageContentType;
  let extension: CleanSupportImage['extension'];
  // Bounds problems in malformed files surface as RangeError: refuse them too.
  try {
    if (data[0] === 0xff && data[1] === 0xd8 && data[2] === 0xff) {
      cleaned = cleanJpeg(data); contentType = 'image/jpeg'; extension = 'jpg';
    } else if (data.subarray(0, 8).equals(pngSignature)) {
      cleaned = cleanPng(data); contentType = 'image/png'; extension = 'png';
    } else if (data.toString('latin1', 0, 4) === 'RIFF') {
      cleaned = cleanWebp(data); contentType = 'image/webp'; extension = 'webp';
    } else {
      throw invalid();
    }
  } catch (error) {
    if (error instanceof SupportChatError) throw error;
    throw invalid();
  }
  return { ...cleaned, contentType, extension, sha256: createHash('sha256').update(cleaned.bytes).digest('hex') };
};
