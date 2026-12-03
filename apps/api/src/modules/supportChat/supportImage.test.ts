import { createHash } from 'node:crypto';
import { describe, expect, it } from 'vitest';
import { SupportChatError } from './supportChat.js';
import { readSupportImage, supportImageMaxBytes } from './supportImage.js';
import {
  animatedWebp, jpegWithExif, pngWithText, progressiveJpeg, webpLossless, webpLossy, webpWithExif
} from './supportImage.fixtures.js';

const invalid = (bytes: Uint8Array) => {
  try { readSupportImage(bytes); } catch (error) {
    expect(error).toBeInstanceOf(SupportChatError);
    return (error as SupportChatError).code;
  }
  throw new Error('Expected the picture to be refused');
};
const contains = (bytes: Uint8Array, text: string) => Buffer.from(bytes).includes(Buffer.from(text, 'latin1'));
const mp4 = Buffer.concat([Buffer.from([0, 0, 0, 0x18]), Buffer.from('ftypmp42', 'latin1'), Buffer.alloc(64, 1)]);

describe('readSupportImage', () => {
  it('keeps a JPEG picture but removes its location, camera and comment, keeping only the orientation', () => {
    expect(contains(jpegWithExif, 'TestCam')).toBe(true);
    expect(contains(jpegWithExif, 'secret comment')).toBe(true);
    const image = readSupportImage(jpegWithExif);
    expect(image).toMatchObject({ contentType: 'image/jpeg', width: 24, height: 16, extension: 'jpg' });
    expect(contains(image.bytes, 'TestCam')).toBe(false);
    expect(contains(image.bytes, 'secret comment')).toBe(false);
    // GPS IFD pointer tag (0x8825) is gone in either byte order.
    expect(contains(image.bytes, '\x88\x25')).toBe(false);
    expect(contains(image.bytes, '\x25\x88')).toBe(false);
    // One small EXIF block right after the start holds orientation 6 only.
    expect([...image.bytes.subarray(0, 4)]).toEqual([0xff, 0xd8, 0xff, 0xe1]);
    expect(image.bytes.readUInt16BE(4)).toBe(34);
    expect(image.bytes.toString('latin1', 6, 12)).toBe('Exif\0\0');
    expect(image.bytes.readUInt16BE(22)).toBe(0x0112);
    expect(image.bytes.readUInt16BE(30)).toBe(6);
    expect([...image.bytes.subarray(-2)]).toEqual([0xff, 0xd9]);
    expect(image.sha256).toBe(createHash('sha256').update(image.bytes).digest('hex'));
    expect(image.bytes.length).toBeLessThan(jpegWithExif.length);
  });

  it('accepts a progressive JPEG and adds no EXIF block when the picture had none', () => {
    const image = readSupportImage(progressiveJpeg);
    expect(image).toMatchObject({ contentType: 'image/jpeg', width: 24, height: 16 });
    expect(contains(image.bytes, 'Exif')).toBe(false);
    expect([...image.bytes.subarray(-2)]).toEqual([0xff, 0xd9]);
  });

  it('drops anything hidden after the end of a JPEG or PNG', () => {
    const jpeg = readSupportImage(Buffer.concat([progressiveJpeg, mp4]));
    expect(contains(jpeg.bytes, 'ftypmp42')).toBe(false);
    expect(jpeg.bytes.equals(readSupportImage(progressiveJpeg).bytes)).toBe(true);
    const png = readSupportImage(Buffer.concat([pngWithText, mp4]));
    expect(contains(png.bytes, 'ftypmp42')).toBe(false);
  });

  it('keeps a PNG picture without its text notes', () => {
    expect(contains(pngWithText, 'Member Name')).toBe(true);
    const image = readSupportImage(pngWithText);
    expect(image).toMatchObject({ contentType: 'image/png', width: 24, height: 16, extension: 'png' });
    expect(contains(image.bytes, 'Member Name')).toBe(false);
    expect(contains(image.bytes, 'tEXt')).toBe(false);
    expect(image.bytes.toString('latin1', image.bytes.length - 8, image.bytes.length - 4)).toBe('IEND');
  });

  it('keeps WebP pictures and removes WebP EXIF, fixing the container size and flags', () => {
    expect(contains(webpWithExif, 'TestCam')).toBe(true);
    const image = readSupportImage(webpWithExif);
    expect(image).toMatchObject({ contentType: 'image/webp', width: 24, height: 16, extension: 'webp' });
    expect(contains(image.bytes, 'TestCam')).toBe(false);
    expect(contains(image.bytes, 'EXIF')).toBe(false);
    expect(image.bytes.readUInt32LE(4)).toBe(image.bytes.length - 8);
    const vp8x = image.bytes.indexOf('VP8X');
    if (vp8x >= 0) expect(image.bytes[vp8x + 8]! & 0x0c).toBe(0);
    expect(readSupportImage(webpLossless)).toMatchObject({ contentType: 'image/webp', width: 24, height: 16 });
    expect(readSupportImage(webpLossy)).toMatchObject({ contentType: 'image/webp', width: 24, height: 16 });
  });

  it('refuses videos, animations and anything that is not a JPEG, PNG or WebP picture', () => {
    expect(invalid(mp4)).toBe('SUPPORT_IMAGE_INVALID');
    expect(invalid(animatedWebp)).toBe('SUPPORT_IMAGE_INVALID');
    expect(invalid(Buffer.from('GIF89a\x01\x00\x01\x00', 'latin1'))).toBe('SUPPORT_IMAGE_INVALID');
    expect(invalid(Buffer.from('<svg xmlns="http://www.w3.org/2000/svg"></svg>'))).toBe('SUPPORT_IMAGE_INVALID');
    expect(invalid(Buffer.alloc(0))).toBe('SUPPORT_IMAGE_INVALID');
    expect(invalid(progressiveJpeg.subarray(0, progressiveJpeg.length - 40))).toBe('SUPPORT_IMAGE_INVALID');
    expect(invalid(pngWithText.subarray(0, pngWithText.length - 12))).toBe('SUPPORT_IMAGE_INVALID');
    expect(invalid(webpLossy.subarray(0, 20))).toBe('SUPPORT_IMAGE_INVALID');
  });

  it('refuses a picture over the size limit or larger than 4096 pixels on a side', () => {
    expect(invalid(Buffer.concat([progressiveJpeg, Buffer.alloc(supportImageMaxBytes)]))).toBe('SUPPORT_IMAGE_TOO_LARGE');
    const wide = Buffer.from(pngWithText);
    wide.writeUInt32BE(5000, 16);
    expect(invalid(wide)).toBe('SUPPORT_IMAGE_INVALID');
  });
});
