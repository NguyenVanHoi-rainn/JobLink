UPDATE "employer_profiles"
SET "employer_type" = CASE
    WHEN NULLIF(BTRIM("tax_code"), '') IS NOT NULL
      OR NULLIF(BTRIM("business_license"), '') IS NOT NULL
      THEN 'COMPANY'::"EmployerType"
    WHEN "phone_verified_at" IS NOT NULL
      AND "identity_verified_at" IS NOT NULL
      THEN 'INDIVIDUAL'::"EmployerType"
    ELSE NULL
  END;

ALTER TABLE "employer_profiles"
ALTER COLUMN "employer_type" DROP DEFAULT,
ALTER COLUMN "employer_type" DROP NOT NULL,
ADD COLUMN "industry" VARCHAR(150),
ADD COLUMN "company_size" VARCHAR(50),
ADD COLUMN "website" VARCHAR(255);
