-- Lets "AdminCapacitySetting" hold a second row, id "alertPush": the owner's
-- choice of which capacity alerts are pushed to the team's phones
-- ({"mode": "ALL" | "PROBLEM_ONLY" | "OFF"}; no row means ALL). It is its own
-- row, not a key of the "global" row, because API code from before this
-- change validates the "global" row strictly and would read the defaults
-- (every plan open) if that row gained a key. Changes no data: the "global"
-- row and every other rule of the table stay as they are, and older API code
-- keeps working because it only reads and writes "global".
ALTER TABLE "AdminCapacitySetting"
    DROP CONSTRAINT "AdminCapacitySetting_single_row",
    ADD CONSTRAINT "AdminCapacitySetting_single_row" CHECK ("id" IN ('global', 'alertPush'));
