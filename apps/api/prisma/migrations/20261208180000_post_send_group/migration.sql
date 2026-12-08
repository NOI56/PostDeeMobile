-- The id the app gives every post of one send that goes as one post per
-- channel, so post lists can show those channels as one row. Additive only:
-- one nullable column, so existing posts stay as they are and older code that
-- never writes it is unaffected.
ALTER TABLE "Post" ADD COLUMN "sendGroupId" TEXT;
