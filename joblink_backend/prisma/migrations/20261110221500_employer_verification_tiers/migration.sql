CREATE TYPE "EmployerType" AS ENUM ('COMPANY', 'INDIVIDUAL');

ALTER TABLE "employer_profiles"
ADD COLUMN "employer_type" "EmployerType" NOT NULL DEFAULT 'COMPANY',
ADD COLUMN "phone_verified_at" TIMESTAMP(3),
ADD COLUMN "phone_otp_requested_at" TIMESTAMP(3),
ADD COLUMN "phone_otp_requested_for" VARCHAR(20),
ADD COLUMN "identity_verified_at" TIMESTAMP(3),
ADD COLUMN "identity_verification_session_id" VARCHAR(255),
ADD COLUMN "tax_verified_at" TIMESTAMP(3);
