CREATE TYPE "ServicePackageKind" AS ENUM ('SERVICE', 'SUBSCRIPTION', 'CREDIT_TOP_UP');
CREATE TYPE "ServiceOrderStatus" AS ENUM ('PENDING_PAYMENT', 'PAID', 'CANCELLED', 'EXPIRED', 'REFUNDED', 'PAYMENT_REVIEW_REQUIRED');
CREATE TYPE "PaymentStatus" AS ENUM ('PENDING', 'VERIFIED', 'FAILED', 'CANCELLED', 'REFUNDED');
CREATE TYPE "WebhookEventStatus" AS ENUM ('RECEIVED', 'VERIFIED', 'REJECTED', 'PROCESSED');
CREATE TYPE "EntitlementStatus" AS ENUM ('ACTIVE', 'EXHAUSTED', 'EXPIRED', 'REVOKED');
CREATE TYPE "EntitlementEntryType" AS ENUM ('GRANT', 'CONSUME', 'REVOKE');

CREATE TABLE "service_packages" (
    "id" UUID NOT NULL,
    "code" VARCHAR(60) NOT NULL,
    "name" VARCHAR(120) NOT NULL,
    "description" TEXT,
    "kind" "ServicePackageKind" NOT NULL,
    "price_vnd" INTEGER NOT NULL,
    "available_to" "EmployerType"[] NOT NULL DEFAULT ARRAY[]::"EmployerType"[],
    "is_active" BOOLEAN NOT NULL DEFAULT true,
    "sort_order" INTEGER NOT NULL DEFAULT 0,
    "version" INTEGER NOT NULL DEFAULT 1,
    "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMP(3) NOT NULL,

    CONSTRAINT "service_packages_pkey" PRIMARY KEY ("id")
);

CREATE TABLE "service_package_benefits" (
    "id" UUID NOT NULL,
    "package_id" UUID NOT NULL,
    "key" VARCHAR(80) NOT NULL,
    "label" VARCHAR(120) NOT NULL,
    "quantity" INTEGER NOT NULL,
    "unit" VARCHAR(30) NOT NULL,
    "duration_days" INTEGER,

    CONSTRAINT "service_package_benefits_pkey" PRIMARY KEY ("id")
);

CREATE TABLE "service_orders" (
    "id" UUID NOT NULL,
    "employer_profile_id" UUID NOT NULL,
    "package_id" UUID,
    "idempotency_key" VARCHAR(120) NOT NULL,
    "package_code" VARCHAR(60) NOT NULL,
    "package_name" VARCHAR(120) NOT NULL,
    "package_kind" "ServicePackageKind" NOT NULL,
    "package_version" INTEGER NOT NULL,
    "amount_vnd" INTEGER NOT NULL,
    "currency" VARCHAR(3) NOT NULL DEFAULT 'VND',
    "status" "ServiceOrderStatus" NOT NULL DEFAULT 'PENDING_PAYMENT',
    "cancellation_reason" VARCHAR(500),
    "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMP(3) NOT NULL,
    "paid_at" TIMESTAMP(3),
    "cancelled_at" TIMESTAMP(3),

    CONSTRAINT "service_orders_pkey" PRIMARY KEY ("id")
);

CREATE TABLE "service_order_benefits" (
    "id" UUID NOT NULL,
    "order_id" UUID NOT NULL,
    "key" VARCHAR(80) NOT NULL,
    "label" VARCHAR(120) NOT NULL,
    "quantity" INTEGER NOT NULL,
    "unit" VARCHAR(30) NOT NULL,
    "duration_days" INTEGER,

    CONSTRAINT "service_order_benefits_pkey" PRIMARY KEY ("id")
);

CREATE TABLE "payment_transactions" (
    "id" UUID NOT NULL,
    "order_id" UUID NOT NULL,
    "provider_code" VARCHAR(40) NOT NULL,
    "provider_transaction_id" VARCHAR(150),
    "idempotency_key" VARCHAR(120) NOT NULL,
    "amount_vnd" INTEGER NOT NULL,
    "currency" VARCHAR(3) NOT NULL DEFAULT 'VND',
    "status" "PaymentStatus" NOT NULL DEFAULT 'PENDING',
    "failure_code" VARCHAR(100),
    "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMP(3) NOT NULL,
    "verified_at" TIMESTAMP(3),

    CONSTRAINT "payment_transactions_pkey" PRIMARY KEY ("id")
);

CREATE TABLE "payment_webhook_events" (
    "id" UUID NOT NULL,
    "provider_code" VARCHAR(40) NOT NULL,
    "event_id" VARCHAR(180) NOT NULL,
    "payload_hash" VARCHAR(128) NOT NULL,
    "status" "WebhookEventStatus" NOT NULL DEFAULT 'RECEIVED',
    "transaction_id" UUID,
    "received_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "processed_at" TIMESTAMP(3),

    CONSTRAINT "payment_webhook_events_pkey" PRIMARY KEY ("id")
);

CREATE TABLE "employer_entitlements" (
    "id" UUID NOT NULL,
    "employer_profile_id" UUID NOT NULL,
    "source_transaction_id" UUID NOT NULL,
    "key" VARCHAR(80) NOT NULL,
    "label" VARCHAR(120) NOT NULL,
    "unit" VARCHAR(30) NOT NULL,
    "granted_quantity" INTEGER NOT NULL,
    "remaining_quantity" INTEGER NOT NULL,
    "status" "EntitlementStatus" NOT NULL DEFAULT 'ACTIVE',
    "starts_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "expires_at" TIMESTAMP(3),
    "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "employer_entitlements_pkey" PRIMARY KEY ("id")
);

CREATE TABLE "service_entitlement_ledger" (
    "id" UUID NOT NULL,
    "entitlement_id" UUID NOT NULL,
    "actor_user_id" UUID,
    "entry_type" "EntitlementEntryType" NOT NULL,
    "quantity" INTEGER NOT NULL,
    "balance_after" INTEGER NOT NULL,
    "idempotency_key" VARCHAR(180) NOT NULL,
    "reason" VARCHAR(500),
    "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "service_entitlement_ledger_pkey" PRIMARY KEY ("id")
);

CREATE UNIQUE INDEX "service_packages_code_key" ON "service_packages"("code");
CREATE INDEX "service_packages_is_active_sort_order_idx" ON "service_packages"("is_active", "sort_order");
CREATE UNIQUE INDEX "service_package_benefits_package_id_key_key" ON "service_package_benefits"("package_id", "key");
CREATE UNIQUE INDEX "service_orders_employer_profile_id_idempotency_key_key" ON "service_orders"("employer_profile_id", "idempotency_key");
CREATE INDEX "service_orders_status_created_at_idx" ON "service_orders"("status", "created_at");
CREATE INDEX "service_orders_employer_profile_id_created_at_idx" ON "service_orders"("employer_profile_id", "created_at");
CREATE UNIQUE INDEX "service_order_benefits_order_id_key_key" ON "service_order_benefits"("order_id", "key");
CREATE UNIQUE INDEX "payment_transactions_idempotency_key_key" ON "payment_transactions"("idempotency_key");
CREATE UNIQUE INDEX "payment_transactions_provider_code_provider_transaction_id_key" ON "payment_transactions"("provider_code", "provider_transaction_id");
CREATE INDEX "payment_transactions_status_created_at_idx" ON "payment_transactions"("status", "created_at");
CREATE INDEX "payment_transactions_order_id_idx" ON "payment_transactions"("order_id");
CREATE UNIQUE INDEX "payment_webhook_events_provider_code_event_id_key" ON "payment_webhook_events"("provider_code", "event_id");
CREATE INDEX "payment_webhook_events_status_received_at_idx" ON "payment_webhook_events"("status", "received_at");
CREATE UNIQUE INDEX "employer_entitlements_source_transaction_id_key_key" ON "employer_entitlements"("source_transaction_id", "key");
CREATE INDEX "employer_entitlements_employer_profile_id_key_status_idx" ON "employer_entitlements"("employer_profile_id", "key", "status");
CREATE INDEX "employer_entitlements_expires_at_idx" ON "employer_entitlements"("expires_at");
CREATE UNIQUE INDEX "service_entitlement_ledger_idempotency_key_key" ON "service_entitlement_ledger"("idempotency_key");
CREATE INDEX "service_entitlement_ledger_entitlement_id_created_at_idx" ON "service_entitlement_ledger"("entitlement_id", "created_at");
CREATE INDEX "service_entitlement_ledger_created_at_idx" ON "service_entitlement_ledger"("created_at");

ALTER TABLE "service_package_benefits" ADD CONSTRAINT "service_package_benefits_package_id_fkey" FOREIGN KEY ("package_id") REFERENCES "service_packages"("id") ON DELETE CASCADE ON UPDATE CASCADE;
ALTER TABLE "service_orders" ADD CONSTRAINT "service_orders_employer_profile_id_fkey" FOREIGN KEY ("employer_profile_id") REFERENCES "employer_profiles"("id") ON DELETE RESTRICT ON UPDATE CASCADE;
ALTER TABLE "service_orders" ADD CONSTRAINT "service_orders_package_id_fkey" FOREIGN KEY ("package_id") REFERENCES "service_packages"("id") ON DELETE SET NULL ON UPDATE CASCADE;
ALTER TABLE "service_order_benefits" ADD CONSTRAINT "service_order_benefits_order_id_fkey" FOREIGN KEY ("order_id") REFERENCES "service_orders"("id") ON DELETE CASCADE ON UPDATE CASCADE;
ALTER TABLE "payment_transactions" ADD CONSTRAINT "payment_transactions_order_id_fkey" FOREIGN KEY ("order_id") REFERENCES "service_orders"("id") ON DELETE RESTRICT ON UPDATE CASCADE;
ALTER TABLE "payment_webhook_events" ADD CONSTRAINT "payment_webhook_events_transaction_id_fkey" FOREIGN KEY ("transaction_id") REFERENCES "payment_transactions"("id") ON DELETE SET NULL ON UPDATE CASCADE;
ALTER TABLE "employer_entitlements" ADD CONSTRAINT "employer_entitlements_employer_profile_id_fkey" FOREIGN KEY ("employer_profile_id") REFERENCES "employer_profiles"("id") ON DELETE RESTRICT ON UPDATE CASCADE;
ALTER TABLE "employer_entitlements" ADD CONSTRAINT "employer_entitlements_source_transaction_id_fkey" FOREIGN KEY ("source_transaction_id") REFERENCES "payment_transactions"("id") ON DELETE RESTRICT ON UPDATE CASCADE;
ALTER TABLE "service_entitlement_ledger" ADD CONSTRAINT "service_entitlement_ledger_entitlement_id_fkey" FOREIGN KEY ("entitlement_id") REFERENCES "employer_entitlements"("id") ON DELETE RESTRICT ON UPDATE CASCADE;
ALTER TABLE "service_entitlement_ledger" ADD CONSTRAINT "service_entitlement_ledger_actor_user_id_fkey" FOREIGN KEY ("actor_user_id") REFERENCES "users"("id") ON DELETE SET NULL ON UPDATE CASCADE;
