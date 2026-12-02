-- Admin console "cost and profit" page. Additive only: one settings row
-- (id "global") with the monthly amounts an owner typed. No member data and
-- no relation to "User"; without a row the API uses built-in starting values.
CREATE TABLE "AdminCostSetting" (
    "id" TEXT NOT NULL,
    "settings" JSONB NOT NULL,
    "version" INTEGER NOT NULL,
    "updatedBy" TEXT NOT NULL,
    "updatedAt" TIMESTAMP(3) NOT NULL,

    CONSTRAINT "AdminCostSetting_pkey" PRIMARY KEY ("id"),
    CONSTRAINT "AdminCostSetting_single_row" CHECK ("id" = 'global'),
    CONSTRAINT "AdminCostSetting_version" CHECK ("version" >= 1)
);
