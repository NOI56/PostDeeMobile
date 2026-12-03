-- Admin console "capacity and sales" page. Additive only: one settings row
-- (id "global") with the plan sales switches and capacity alert levels an
-- owner saved. No member data and no relation to "User"; without a row every
-- plan is open and the API uses the built-in alert levels.
CREATE TABLE "AdminCapacitySetting" (
    "id" TEXT NOT NULL,
    "settings" JSONB NOT NULL,
    "version" INTEGER NOT NULL,
    "updatedBy" TEXT NOT NULL,
    "updatedAt" TIMESTAMP(3) NOT NULL,

    CONSTRAINT "AdminCapacitySetting_pkey" PRIMARY KEY ("id"),
    CONSTRAINT "AdminCapacitySetting_single_row" CHECK ("id" = 'global'),
    CONSTRAINT "AdminCapacitySetting_version" CHECK ("version" >= 1)
);
