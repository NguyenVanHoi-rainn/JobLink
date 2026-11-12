ALTER TABLE "conversations"
ADD COLUMN "application_id" UUID;

CREATE UNIQUE INDEX "conversations_application_id_key"
ON "conversations"("application_id");

ALTER TABLE "conversations"
ADD CONSTRAINT "conversations_application_id_fkey"
FOREIGN KEY ("application_id") REFERENCES "applications"("id")
ON DELETE SET NULL ON UPDATE CASCADE;
