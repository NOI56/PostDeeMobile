-- Optional English version of a service notice for members whose app is not
-- in Thai. Additive only: two nullable columns, so existing notices keep
-- working and older code that never writes them is unaffected. Both or
-- neither, like the admin form and the API reader require.
ALTER TABLE "ServiceIncident" ADD COLUMN "titleEn" TEXT,
ADD COLUMN "messageEn" TEXT;

ALTER TABLE "ServiceIncident" ADD CONSTRAINT "ServiceIncident_english"
  CHECK (("titleEn" IS NULL) = ("messageEn" IS NULL));
