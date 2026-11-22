import type { UploadMetadata } from '../storage/videoStorage.js';

export const aiCaptionVideoUploadPurpose = 'ai-caption-video' as const;
export const aiCaptionVideoUploadInvalidCode = 'UPLOAD_AI_CAPTION_VIDEO_INVALID' as const;
export const aiEditAudioUploadPurpose = 'ai-edit-audio' as const;
export const aiEditAudioUploadMaxBytes = 25 * 1024 * 1024;
export const aiEditAudioUploadInvalidCode = 'UPLOAD_AI_EDIT_AUDIO_INVALID' as const;
export const aiEditVisualProxyUploadPurpose = 'ai-edit-visual-proxy' as const;
export const aiEditVisualProxyUploadMaxBytes = 50 * 1024 * 1024;
export const aiEditVisualProxyUploadInvalidCode =
  'UPLOAD_AI_EDIT_VISUAL_PROXY_INVALID' as const;
// A post's small display-only still (the app makes a 288x512 JPEG of about
// 20-40 KB). POST /posts checks the finished upload against the same limit.
export const postThumbnailUploadPurpose = 'post-thumbnail' as const;
export const postThumbnailUploadMaxBytes = 256 * 1024;
export const postThumbnailUploadInvalidCode = 'UPLOAD_POST_THUMBNAIL_INVALID' as const;

// The R2 object key is derived separately; this bounds the stored name only.
const maxUploadFileNameLength = 255;
// Exact types the app uploads (MP4 videos, JPEG frames/covers) plus common
// phone-native formats. Parameters or other subtypes are refused.
const supportedGeneralContentTypes = new Set([
  'video/mp4',
  'video/quicktime',
  'image/jpeg',
  'image/png',
  'image/webp'
]);

const isPositiveNumber = (value: unknown): value is number =>
  typeof value === 'number' && Number.isFinite(value) && value > 0;

const readOptionalPositiveNumber = (value: unknown) => (isPositiveNumber(value) ? value : undefined);

type ReadUploadMetadataOptions = {
  maxSizeBytes: number;
};

const isVerticalNineBySixteen = ({ width, height }: { width: number; height: number }) => {
  if (height <= width) {
    return false;
  }

  const expectedHeight = (width * 16) / 9;
  const tolerance = expectedHeight * 0.02;

  return Math.abs(height - expectedHeight) <= tolerance;
};

export const readUploadMetadata = (body: unknown, { maxSizeBytes }: ReadUploadMetadataOptions) => {
  const payload = body && typeof body === 'object' ? (body as Record<string, unknown>) : {};
  const fileName = typeof payload.fileName === 'string' ? payload.fileName.trim() : '';
  const contentType = typeof payload.contentType === 'string' ? payload.contentType.trim() : '';
  const sizeBytes = payload.sizeBytes;
  const width = readOptionalPositiveNumber(payload.width);
  const height = readOptionalPositiveNumber(payload.height);

  if (fileName.length > maxUploadFileNameLength) {
    return {
      ok: false as const,
      message: `fileName must not exceed ${maxUploadFileNameLength} characters`
    };
  }

  if (payload.purpose === aiCaptionVideoUploadPurpose) {
    const hasNoDimensions = payload.width === undefined && payload.height === undefined;
    const hasValidDimensions =
      isPositiveNumber(payload.width) &&
      Number.isInteger(payload.width) &&
      isPositiveNumber(payload.height) &&
      Number.isInteger(payload.height);
    const isValidAiCaptionVideo =
      fileName.toLowerCase().endsWith('.mp4') &&
      contentType === 'video/mp4' &&
      isPositiveNumber(sizeBytes) &&
      sizeBytes <= maxSizeBytes &&
      (hasNoDimensions || hasValidDimensions);

    if (!isValidAiCaptionVideo) {
      return {
        ok: false as const,
        code: aiCaptionVideoUploadInvalidCode,
        message: `AI caption video must be an MP4 video/mp4 file no larger than ${maxSizeBytes} bytes; dimensions must both be positive integers or omitted.`
      };
    }

    return {
      ok: true as const,
      metadata: {
        fileName,
        contentType,
        sizeBytes,
        width,
        height
      }
    };
  }

  if (payload.purpose === aiEditAudioUploadPurpose) {
    const hasDimensions = payload.width !== undefined || payload.height !== undefined;
    const audioSizeLimit = Math.min(maxSizeBytes, aiEditAudioUploadMaxBytes);
    const isValidAiEditAudio =
      fileName.toLowerCase().endsWith('.m4a') &&
      contentType === 'audio/mp4' &&
      isPositiveNumber(sizeBytes) &&
      sizeBytes <= audioSizeLimit &&
      !hasDimensions;

    if (!isValidAiEditAudio) {
      return {
        ok: false as const,
        code: aiEditAudioUploadInvalidCode,
        message: 'AI edit audio must be an M4A audio/mp4 file no larger than 25 MiB.'
      };
    }

    return {
      ok: true as const,
      metadata: {
        fileName,
        contentType,
        sizeBytes,
        width,
        height
      }
    };
  }

  if (payload.purpose === postThumbnailUploadPurpose) {
    const hasNoDimensions = payload.width === undefined && payload.height === undefined;
    const hasValidDimensions =
      isPositiveNumber(payload.width) &&
      Number.isInteger(payload.width) &&
      isPositiveNumber(payload.height) &&
      Number.isInteger(payload.height);
    const lowerFileName = fileName.toLowerCase();
    const isValidThumbnail =
      (lowerFileName.endsWith('.jpg') || lowerFileName.endsWith('.jpeg')) &&
      contentType === 'image/jpeg' &&
      isPositiveNumber(sizeBytes) &&
      Number.isInteger(sizeBytes) &&
      sizeBytes <= Math.min(maxSizeBytes, postThumbnailUploadMaxBytes) &&
      (hasNoDimensions || hasValidDimensions);

    if (!isValidThumbnail) {
      return {
        ok: false as const,
        code: postThumbnailUploadInvalidCode,
        message: 'A post thumbnail must be a .jpg image/jpeg file no larger than 256 KiB; dimensions must both be positive integers or omitted.'
      };
    }

    return {
      ok: true as const,
      metadata: {
        fileName,
        contentType,
        sizeBytes,
        width,
        height
      }
    };
  }

  if (payload.purpose === aiEditVisualProxyUploadPurpose) {
    const hasDimensions = payload.width !== undefined || payload.height !== undefined;
    const proxySizeLimit = Math.min(maxSizeBytes, aiEditVisualProxyUploadMaxBytes);
    const isValidVisualProxy =
      fileName.toLowerCase().endsWith('.mp4') &&
      contentType === 'video/mp4' &&
      isPositiveNumber(sizeBytes) &&
      sizeBytes <= proxySizeLimit &&
      !hasDimensions;

    if (!isValidVisualProxy) {
      return {
        ok: false as const,
        code: aiEditVisualProxyUploadInvalidCode,
        message: 'AI edit visual proxy must be an MP4 video/mp4 file no larger than 50 MiB.'
      };
    }

    return {
      ok: true as const,
      metadata: {
        fileName,
        contentType,
        sizeBytes,
        width,
        height
      }
    };
  }

  // Videos are the main upload; images are accepted too for AI-caption frames.
  const isSupportedContentType = supportedGeneralContentTypes.has(contentType.toLowerCase());

  if (!fileName || !isSupportedContentType || !isPositiveNumber(sizeBytes)) {
    return {
      ok: false as const,
      message: 'fileName, a video or image contentType, and positive sizeBytes are required'
    };
  }

  if (sizeBytes > maxSizeBytes) {
    return {
      ok: false as const,
      message: `File is larger than the configured upload limit of ${maxSizeBytes} bytes.`
    };
  }

  // Post videos may have any shape (landscape, square, 9:16); the app makes
  // the copies a platform needs before posting. Images keep the 9:16 rule.
  // The message text is unchanged because installed apps translate it.
  const isVideo = contentType.toLowerCase().startsWith('video/');
  if (!isVideo && width !== undefined && height !== undefined && !isVerticalNineBySixteen({ width, height })) {
    return {
      ok: false as const,
      message: 'Use a vertical 9:16 video, such as 1080x1920.'
    };
  }

  return {
    ok: true as const,
    metadata: {
      fileName,
      contentType,
      sizeBytes,
      width,
      height
    }
  };
};
